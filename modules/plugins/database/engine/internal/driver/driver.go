// Package driver holds what every database backend shares: the connection
// settings a session is opened with, the shape of a result, and the interface
// the session manager drives.
package driver

import (
	"context"
	"encoding/hex"
	"fmt"
	"sort"
	"sync"
	"unicode/utf8"
)

// Params are the connection settings sent by the editor. Either URL or the
// individual fields are set.
type Params struct {
	Type     string            `json:"type"`
	URL      string            `json:"url,omitempty"`
	Host     string            `json:"host,omitempty"`
	Port     int               `json:"port,omitempty"`
	Username string            `json:"username,omitempty"`
	Password string            `json:"password,omitempty"`
	Database string            `json:"db,omitempty"`
	Path     string            `json:"path,omitempty"`
	SSL      *bool             `json:"ssl,omitempty"`
	Options  map[string]string `json:"options,omitempty"`
}

// Limits bound what one statement may send back to the editor.
type Limits struct {
	// MaxRows is how many rows of a result are kept; 0 keeps all of them.
	MaxRows int
	// MaxCell is how many bytes of one value are kept; 0 keeps all of them.
	MaxCell int
}

// Value classes: what the grid highlights by and what a JSON export quotes.
const (
	ClassNumber   = "number"
	ClassString   = "string"
	ClassBoolean  = "boolean"
	ClassDateTime = "datetime"
	ClassUUID     = "uuid"
	ClassJSON     = "json"
	ClassBinary   = "binary"
)

// Column describes one column of a result.
type Column struct {
	Name  string `json:"name"`
	Type  string `json:"type"`
	Class string `json:"class"`
}

// Result is what one statement produced: rows, or a count of changed rows, or
// an error. A cell is nil for NULL, else the value as text.
type Result struct {
	Statement string      `json:"statement"`
	Columns   []Column    `json:"columns,omitempty"`
	Rows      [][]*string `json:"rows"`
	// HasRows tells a statement that returned a (possibly empty) set of rows
	// from one that returned none (UPDATE, CREATE ...).
	HasRows bool `json:"has_rows"`
	// Total is how many rows the statement returned, also the ones dropped
	// beyond Limits.MaxRows.
	Total int64 `json:"total"`
	// Affected is the number of rows changed, -1 when the database did not say.
	Affected int64 `json:"affected"`
	// Truncated: rows beyond Limits.MaxRows were dropped.
	Truncated bool `json:"truncated,omitempty"`
	// Cut lists the [row, column] of values shortened to Limits.MaxCell.
	Cut       [][2]int `json:"cut,omitempty"`
	Tag       string   `json:"tag,omitempty"`
	Notices   []string `json:"notices,omitempty"`
	ElapsedMs float64  `json:"elapsed_ms"`
	Error     string   `json:"error,omitempty"`
}

// Statement is one write of Conn.Apply.
type Statement struct {
	SQL string `json:"sql"`
	// Params are bound as text; nil is NULL.
	Params []*string `json:"params"`
	// Expect is the number of rows the statement must change; a negative
	// value accepts any count.
	Expect int64 `json:"expect"`
}

// Transaction states reported by Conn.TxState.
const (
	TxIdle    = "idle"
	TxActive  = "active"
	TxFailed  = "failed"
	TxUnknown = "unknown"
)

// Conn is one connection to a database. Its methods are never called
// concurrently, except Cancel, which interrupts a Run in progress.
type Conn interface {
	// Run executes every statement of text in order, calling emit once per
	// statement. It stops at the first statement that fails; that statement is
	// emitted with Error set.
	Run(ctx context.Context, text string, limits Limits, emit func(*Result))
	// Apply runs the statements as one unit: all of them, each changing the
	// number of rows it expects, or none. Inside a transaction the user
	// opened it uses a savepoint and leaves the transaction open.
	Apply(ctx context.Context, statements []Statement) error
	// Cancel interrupts the Run in progress, if any.
	Cancel()
	// TxState reports whether a transaction is open.
	TxState() string
	// Alive reports whether the connection can still be used.
	Alive() bool
	// Dedicated reports whether a second connection with the same Params
	// reaches the same data (false for an in-memory database).
	Dedicated() bool
	Close() error
}

// Opener opens a connection of one database type.
type Opener func(ctx context.Context, params Params) (Conn, error)

var (
	mu      sync.RWMutex
	openers = map[string]Opener{}
)

// Register makes a database type available under the given names.
func Register(open Opener, names ...string) {
	mu.Lock()
	defer mu.Unlock()
	for _, name := range names {
		openers[name] = open
	}
}

// Types lists the registered database types.
func Types() []string {
	mu.RLock()
	defer mu.RUnlock()
	names := make([]string, 0, len(openers))
	for name := range openers {
		names = append(names, name)
	}
	sort.Strings(names)
	return names
}

// Open opens a connection of params.Type.
func Open(ctx context.Context, params Params) (Conn, error) {
	mu.RLock()
	open := openers[params.Type]
	mu.RUnlock()
	if open == nil {
		return nil, fmt.Errorf("unsupported database type %q", params.Type)
	}
	return open(ctx, params)
}

// Text turns the bytes of a textual value into a cell, shortened to
// limits.MaxCell on a character boundary. cut reports whether it was shortened.
func Text(value []byte, limits Limits) (cell *string, cut bool) {
	if limits.MaxCell > 0 && len(value) > limits.MaxCell {
		end := limits.MaxCell
		for end > 0 && !utf8.RuneStart(value[end]) {
			end--
		}
		value, cut = value[:end], true
	}
	text := string(value)
	return &text, cut
}

// Binary turns bytes that are not text into a cell: `\x` followed by their
// hexadecimal digits, shortened to limits.MaxCell bytes of the original.
func Binary(value []byte, limits Limits) (cell *string, cut bool) {
	if limits.MaxCell > 0 && len(value) > limits.MaxCell {
		value, cut = value[:limits.MaxCell], true
	}
	text := `\x` + hex.EncodeToString(value)
	return &text, cut
}

// Collector gathers the rows of one result under Limits.
type Collector struct {
	Result *Result
	limits Limits
}

// NewCollector starts a result with rows for the given columns.
func NewCollector(statement string, columns []Column, limits Limits) *Collector {
	return &Collector{
		Result: &Result{Statement: statement, Columns: columns, HasRows: true, Rows: [][]*string{}, Affected: -1},
		limits: limits,
	}
}

// Full reports whether further rows will be dropped.
func (c *Collector) Full() bool {
	return c.limits.MaxRows > 0 && len(c.Result.Rows) >= c.limits.MaxRows
}

// Add counts a row and keeps it unless the result is full. cell returns the
// value of a column and whether it was cut; it is only called for kept rows.
func (c *Collector) Add(cell func(column int) (*string, bool)) {
	c.Result.Total++
	if c.Full() {
		c.Result.Truncated = true
		return
	}
	row := make([]*string, len(c.Result.Columns))
	index := len(c.Result.Rows)
	for i := range row {
		value, cut := cell(i)
		row[i] = value
		if cut {
			c.Result.Cut = append(c.Result.Cut, [2]int{index, i})
		}
	}
	c.Result.Rows = append(c.Result.Rows, row)
}
