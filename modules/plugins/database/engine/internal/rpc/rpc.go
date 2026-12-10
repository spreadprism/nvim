// Package rpc is the engine's wire protocol: one JSON message per line.
//
//	request       {"id": 1, "method": "run", "params": {...}}
//	reply         {"id": 1, "result": {...}}   or   {"id": 1, "error": "..."}
//	notification  {"method": "result", "params": {...}}   (engine to editor)
package rpc

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"sync"
)

type request struct {
	ID     *int64          `json:"id"`
	Method string          `json:"method"`
	Params json.RawMessage `json:"params"`
}

type reply struct {
	ID     int64   `json:"id"`
	Result any     `json:"result"`
	Error  *string `json:"error,omitempty"`
}

type notification struct {
	Method string `json:"method"`
	Params any    `json:"params"`
}

// Handler answers one request. Notify sends notifications while it runs.
type Handler func(params json.RawMessage, notify Notify) (any, error)

// Notify sends a notification to the editor.
type Notify func(method string, params any)

// Server reads requests from in and writes replies to out.
type Server struct {
	handlers map[string]Handler
	out      *bufio.Writer
	mu       sync.Mutex
	pending  sync.WaitGroup
}

// NewServer returns a server writing to out.
func NewServer(out io.Writer) *Server {
	return &Server{handlers: map[string]Handler{}, out: bufio.NewWriter(out)}
}

// Handle registers the handler of a method.
func (s *Server) Handle(method string, handler Handler) {
	s.handlers[method] = handler
}

func (s *Server) write(message any) {
	data, err := json.Marshal(message)
	if err != nil {
		text := fmt.Sprintf("engine could not encode a message: %v", err)
		data, _ = json.Marshal(notification{Method: "log", Params: text})
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	s.out.Write(data)
	s.out.WriteByte('\n')
	s.out.Flush()
}

// Notify sends a notification to the editor.
func (s *Server) Notify(method string, params any) {
	s.write(notification{Method: method, Params: params})
}

// Serve handles requests until in is closed, each in its own goroutine: a
// long query must not hold up a cancel. It returns once in is closed and every
// request in flight was answered.
func (s *Server) Serve(in io.Reader) error {
	reader := bufio.NewReaderSize(in, 1<<16)
	for {
		line, err := reader.ReadBytes('\n')
		if len(line) > 1 {
			s.dispatch(line)
		}
		if err != nil {
			s.pending.Wait()
			if err == io.EOF {
				return nil
			}
			return err
		}
	}
}

func (s *Server) dispatch(line []byte) {
	var req request
	if err := json.Unmarshal(line, &req); err != nil {
		s.Notify("log", fmt.Sprintf("engine could not read a message: %v", err))
		return
	}
	handler := s.handlers[req.Method]
	s.pending.Add(1)
	go func() {
		defer s.pending.Done()
		var (
			result any
			err    error
		)
		if handler == nil {
			err = fmt.Errorf("unknown method %q", req.Method)
		} else {
			result, err = s.call(handler, req.Params)
		}
		if req.ID == nil {
			return
		}
		out := reply{ID: *req.ID, Result: result}
		if err != nil {
			text := err.Error()
			out.Error, out.Result = &text, nil
		}
		s.write(out)
	}()
}

// call runs a handler, turning a panic into an error: one broken request must
// not take every open session down with it.
func (s *Server) call(handler Handler, params json.RawMessage) (result any, err error) {
	defer func() {
		if r := recover(); r != nil {
			err = fmt.Errorf("engine bug: %v", r)
		}
	}()
	return handler(params, s.Notify)
}
