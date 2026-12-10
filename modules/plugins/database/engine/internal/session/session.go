// Package session keeps the open connections and implements the engine's
// methods on top of them.
//
// A session has two connections. `main` runs what the user typed: it is where
// their transaction, their SET and their temporary tables live. `meta` serves
// the editor's own questions (schema browser, completion), so those never wait
// behind a long query and never land inside the user's transaction.
package session

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"sync"
	"time"

	"database-engine/internal/driver"
	"database-engine/internal/rpc"
)

const connectTimeout = 15 * time.Second

type session struct {
	params driver.Params

	// run guards main: one run at a time
	run  sync.Mutex
	main driver.Conn
	busy bool
	// results of the last run, kept for paging
	results []*driver.Result
	// state guards busy, results and the main pointer read by cancel
	state sync.Mutex

	// query guards meta
	query sync.Mutex
	meta  driver.Conn
}

// Manager owns every session of the engine.
type Manager struct {
	mu       sync.Mutex
	sessions map[string]*session
	next     int
}

// NewManager returns an empty manager.
func NewManager() *Manager {
	return &Manager{sessions: map[string]*session{}}
}

// Register adds the manager's methods to the server.
func (m *Manager) Register(server *rpc.Server) {
	server.Handle("hello", m.hello)
	server.Handle("open", m.open)
	server.Handle("close", m.close)
	server.Handle("run", m.runMethod)
	server.Handle("rows", m.rows)
	server.Handle("cancel", m.cancel)
	server.Handle("query", m.queryMethod)
	server.Handle("apply", m.apply)
}

// CloseAll closes every connection; called when the editor goes away.
func (m *Manager) CloseAll() {
	m.mu.Lock()
	defer m.mu.Unlock()
	for id, s := range m.sessions {
		s.closeConns()
		delete(m.sessions, id)
	}
}

func (s *session) closeConns() {
	s.state.Lock()
	main := s.main
	s.main = nil
	s.state.Unlock()
	if main != nil {
		main.Cancel()
		main.Close()
	}
	s.query.Lock()
	if s.meta != nil && s.meta != main {
		s.meta.Close()
	}
	s.meta = nil
	s.query.Unlock()
}

func (m *Manager) get(id string) (*session, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	s := m.sessions[id]
	if s == nil {
		return nil, fmt.Errorf("no session %q", id)
	}
	return s, nil
}

func decode(params json.RawMessage, into any) error {
	if len(params) == 0 {
		return nil
	}
	return json.Unmarshal(params, into)
}

// Version is the protocol version; the editor refuses an engine it does not match.
const Version = 1

func (m *Manager) hello(json.RawMessage, rpc.Notify) (any, error) {
	return map[string]any{"version": Version, "types": driver.Types()}, nil
}

func (m *Manager) open(raw json.RawMessage, _ rpc.Notify) (any, error) {
	var params driver.Params
	if err := decode(raw, &params); err != nil {
		return nil, err
	}
	ctx, cancel := context.WithTimeout(context.Background(), connectTimeout)
	defer cancel()
	conn, err := driver.Open(ctx, params)
	if err != nil {
		return nil, err
	}
	m.mu.Lock()
	m.next++
	id := fmt.Sprintf("s%d", m.next)
	m.sessions[id] = &session{params: params, main: conn}
	m.mu.Unlock()
	return map[string]any{"session": id, "tx": conn.TxState()}, nil
}

func (m *Manager) close(raw json.RawMessage, _ rpc.Notify) (any, error) {
	var p struct {
		Session string `json:"session"`
	}
	if err := decode(raw, &p); err != nil {
		return nil, err
	}
	m.mu.Lock()
	s := m.sessions[p.Session]
	delete(m.sessions, p.Session)
	m.mu.Unlock()
	if s != nil {
		s.closeConns()
	}
	return true, nil
}

// ensureMain returns the main connection, reopening it when it was lost.
// reconnected tells the editor the session state (transaction, SET) is gone.
func (s *session) ensureMain() (conn driver.Conn, reconnected bool, err error) {
	s.state.Lock()
	conn = s.main
	s.state.Unlock()
	if conn != nil && conn.Alive() {
		return conn, false, nil
	}
	if conn != nil {
		conn.Close()
	}
	ctx, cancel := context.WithTimeout(context.Background(), connectTimeout)
	defer cancel()
	conn, err = driver.Open(ctx, s.params)
	if err != nil {
		s.state.Lock()
		s.main = nil
		s.state.Unlock()
		return nil, false, err
	}
	s.state.Lock()
	s.main = conn
	s.state.Unlock()
	return conn, true, nil
}

type runParams struct {
	Session string `json:"session"`
	// Token is echoed in every notification of the run.
	Token    any    `json:"token"`
	Text     string `json:"text"`
	PageSize int    `json:"page_size"`
	MaxRows  int    `json:"max_rows"`
	MaxCell  int    `json:"max_cell"`
}

// page is what the editor is sent of a result: everything but the rows beyond
// the first page.
type page struct {
	*driver.Result
	Rows   [][]*string `json:"rows"`
	Index  int         `json:"index"`
	Stored int         `json:"stored"`
	Token  any         `json:"token,omitempty"`
}

func firstPage(result *driver.Result, index, size int, token any) page {
	rows := result.Rows
	if size > 0 && len(rows) > size {
		rows = rows[:size]
	}
	return page{Result: result, Rows: rows, Index: index, Stored: len(result.Rows), Token: token}
}

// runMethod runs text on the main connection. Each statement is announced by a
// `result` notification as it finishes; the reply closes the run.
func (m *Manager) runMethod(raw json.RawMessage, notify rpc.Notify) (any, error) {
	var p runParams
	if err := decode(raw, &p); err != nil {
		return nil, err
	}
	s, err := m.get(p.Session)
	if err != nil {
		return nil, err
	}

	s.state.Lock()
	if s.busy {
		s.state.Unlock()
		return nil, errors.New("a query is already running on this connection")
	}
	s.busy = true
	s.results = nil
	s.state.Unlock()
	s.run.Lock()
	defer func() {
		s.state.Lock()
		s.busy = false
		s.state.Unlock()
		s.run.Unlock()
	}()

	conn, reconnected, err := s.ensureMain()
	if err != nil {
		return nil, err
	}

	var results []*driver.Result
	limits := driver.Limits{MaxRows: p.MaxRows, MaxCell: p.MaxCell}
	started := time.Now()
	conn.Run(context.Background(), p.Text, limits, func(result *driver.Result) {
		index := len(results)
		results = append(results, result)
		notify("result", firstPage(result, index, p.PageSize, p.Token))
	})

	s.state.Lock()
	s.results = results
	s.state.Unlock()

	failed := ""
	if n := len(results); n > 0 {
		failed = results[n-1].Error
	}
	return map[string]any{
		"results":     len(results),
		"elapsed_ms":  float64(time.Since(started).Microseconds()) / 1000,
		"tx":          conn.TxState(),
		"reconnected": reconnected,
		"alive":       conn.Alive(),
		"error":       failed,
	}, nil
}

// rows returns a page of a result of the last run.
func (m *Manager) rows(raw json.RawMessage, _ rpc.Notify) (any, error) {
	var p struct {
		Session string `json:"session"`
		Result  int    `json:"result"`
		Offset  int    `json:"offset"`
		Limit   int    `json:"limit"`
	}
	if err := decode(raw, &p); err != nil {
		return nil, err
	}
	s, err := m.get(p.Session)
	if err != nil {
		return nil, err
	}
	s.state.Lock()
	defer s.state.Unlock()
	if p.Result < 0 || p.Result >= len(s.results) {
		return nil, errors.New("that result is gone: run the query again")
	}
	result := s.results[p.Result]
	start := min(max(p.Offset, 0), len(result.Rows))
	end := len(result.Rows)
	if p.Limit > 0 {
		end = min(start+p.Limit, end)
	}
	// cut marks are relative to the result, so the page needs its own
	cut := [][2]int{}
	for _, mark := range result.Cut {
		if mark[0] >= start && mark[0] < end {
			cut = append(cut, [2]int{mark[0] - start, mark[1]})
		}
	}
	return map[string]any{"rows": result.Rows[start:end], "offset": start, "cut": cut}, nil
}

func (m *Manager) cancel(raw json.RawMessage, _ rpc.Notify) (any, error) {
	var p struct {
		Session string `json:"session"`
	}
	if err := decode(raw, &p); err != nil {
		return nil, err
	}
	s, err := m.get(p.Session)
	if err != nil {
		return nil, err
	}
	s.state.Lock()
	conn, busy := s.main, s.busy
	s.state.Unlock()
	if conn == nil || !busy {
		return false, nil
	}
	conn.Cancel()
	return true, nil
}

// ensureMeta returns the connection the editor's own queries use.
func (s *session) ensureMeta() (driver.Conn, error) {
	if s.meta != nil && s.meta.Alive() {
		return s.meta, nil
	}
	if s.meta != nil {
		s.meta.Close()
		s.meta = nil
	}
	ctx, cancel := context.WithTimeout(context.Background(), connectTimeout)
	defer cancel()
	conn, err := driver.Open(ctx, s.params)
	if err != nil {
		return nil, err
	}
	s.meta = conn
	return conn, nil
}

// queryMethod runs text for the editor itself and returns every result whole.
func (m *Manager) queryMethod(raw json.RawMessage, _ rpc.Notify) (any, error) {
	var p struct {
		Session string `json:"session"`
		Text    string `json:"text"`
		MaxRows int    `json:"max_rows"`
	}
	if err := decode(raw, &p); err != nil {
		return nil, err
	}
	s, err := m.get(p.Session)
	if err != nil {
		return nil, err
	}

	run := func(conn driver.Conn) (any, error) {
		results := []*driver.Result{}
		conn.Run(context.Background(), p.Text, driver.Limits{MaxRows: p.MaxRows}, func(result *driver.Result) {
			results = append(results, result)
		})
		return map[string]any{"results": results}, nil
	}

	s.state.Lock()
	main := s.main
	s.state.Unlock()
	// a database only this connection can see (sqlite in memory): share it
	if main != nil && !main.Dedicated() {
		s.run.Lock()
		defer s.run.Unlock()
		conn, _, err := s.ensureMain()
		if err != nil {
			return nil, err
		}
		return run(conn)
	}

	s.query.Lock()
	defer s.query.Unlock()
	conn, err := s.ensureMeta()
	if err != nil {
		return nil, err
	}
	return run(conn)
}

// apply writes edits through the main connection, all or nothing.
func (m *Manager) apply(raw json.RawMessage, _ rpc.Notify) (any, error) {
	var p struct {
		Session    string             `json:"session"`
		Statements []driver.Statement `json:"statements"`
	}
	if err := decode(raw, &p); err != nil {
		return nil, err
	}
	s, err := m.get(p.Session)
	if err != nil {
		return nil, err
	}
	s.state.Lock()
	if s.busy {
		s.state.Unlock()
		return nil, errors.New("a query is running on this connection")
	}
	s.busy = true
	s.state.Unlock()
	s.run.Lock()
	defer func() {
		s.state.Lock()
		s.busy = false
		s.state.Unlock()
		s.run.Unlock()
	}()

	conn, reconnected, err := s.ensureMain()
	if err != nil {
		return nil, err
	}
	if reconnected {
		// the transaction the edits were made in is gone with the connection
		return nil, errors.New("the connection was lost and reopened: run the query again before writing")
	}
	started := time.Now()
	if err := conn.Apply(context.Background(), p.Statements); err != nil {
		return nil, err
	}
	return map[string]any{
		"tx":         conn.TxState(),
		"elapsed_ms": float64(time.Since(started).Microseconds()) / 1000,
	}, nil
}
