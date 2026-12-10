// Package sqlite opens SQLite database files through ncruces/go-sqlite3, a
// SQLite that needs no C compiler. SQLite itself says where a statement ends
// (the tail of sqlite3_prepare), so scripts are split exactly.
package sqlite

import (
	"context"
	"errors"
	"fmt"
	"net/url"
	"strings"
	"sync"
	"time"

	"github.com/ncruces/go-sqlite3"

	"database-engine/internal/driver"
	"database-engine/internal/split"
)

func init() {
	driver.Register(Open, "sqlite", "sqlite3")
}

type conn struct {
	db     *sqlite3.Conn
	memory bool

	mu     sync.Mutex
	cancel context.CancelFunc
}

// path of the database file: the `path` field, or the one of a sqlite: URL.
func path(p driver.Params) string {
	if p.Path != "" {
		return p.Path
	}
	if p.URL != "" {
		rest := p.URL
		for _, prefix := range []string{"sqlite3://", "sqlite://", "sqlite3:", "sqlite:", "file://", "file:"} {
			if strings.HasPrefix(rest, prefix) {
				rest = strings.TrimPrefix(rest, prefix)
				break
			}
		}
		if i := strings.IndexByte(rest, '?'); i >= 0 {
			rest = rest[:i]
		}
		if decoded, err := url.PathUnescape(rest); err == nil {
			rest = decoded
		}
		return rest
	}
	return p.Database
}

// Open opens a database file; an empty path or ":memory:" is a private
// in-memory database.
func Open(_ context.Context, params driver.Params) (driver.Conn, error) {
	file := path(params)
	memory := file == "" || file == ":memory:"
	if memory {
		file = ":memory:"
	}
	db, err := sqlite3.Open(file)
	if err != nil {
		return nil, err
	}
	// a locked database is waited for instead of failing at once
	db.Exec("PRAGMA busy_timeout = 5000")
	return &conn{db: db, memory: memory}, nil
}

func (c *conn) Close() error    { return c.db.Close() }
func (c *conn) Alive() bool     { return true }
func (c *conn) Dedicated() bool { return !c.memory }

func (c *conn) TxState() string {
	if c.db.GetAutocommit() {
		return driver.TxIdle
	}
	return driver.TxActive
}

func (c *conn) Cancel() {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.cancel != nil {
		c.cancel()
	}
}

// interruptible makes the statements run until the returned function is
// called stoppable by Cancel.
func (c *conn) interruptible() func() {
	ctx, cancel := context.WithCancel(context.Background())
	c.mu.Lock()
	c.cancel = cancel
	c.mu.Unlock()
	old := c.db.SetInterrupt(ctx)
	return func() {
		c.db.SetInterrupt(old)
		c.mu.Lock()
		c.cancel = nil
		c.mu.Unlock()
		cancel()
	}
}

// class of a declared column type, following SQLite's affinity rules.
func class(declared string) string {
	upper := strings.ToUpper(declared)
	switch {
	case upper == "":
		return ""
	case strings.Contains(upper, "BOOL"):
		return driver.ClassBoolean
	case strings.Contains(upper, "INT"):
		return driver.ClassNumber
	case strings.Contains(upper, "JSON"):
		return driver.ClassJSON
	case strings.Contains(upper, "UUID"):
		return driver.ClassUUID
	case strings.Contains(upper, "DATE"), strings.Contains(upper, "TIME"):
		return driver.ClassDateTime
	case strings.Contains(upper, "CHAR"), strings.Contains(upper, "CLOB"), strings.Contains(upper, "TEXT"):
		return driver.ClassString
	case strings.Contains(upper, "BLOB"):
		return driver.ClassBinary
	case strings.Contains(upper, "REAL"), strings.Contains(upper, "FLOA"), strings.Contains(upper, "DOUB"),
		strings.Contains(upper, "NUM"), strings.Contains(upper, "DEC"):
		return driver.ClassNumber
	}
	return driver.ClassString
}

func message(err error) string {
	return "Error: " + strings.TrimPrefix(err.Error(), "sqlite3: ")
}

func (c *conn) Run(_ context.Context, text string, limits driver.Limits, emit func(*driver.Result)) {
	done := c.interruptible()
	defer done()

	rest := text
	for strings.TrimSpace(rest) != "" {
		started := time.Now()
		stmt, tail, err := c.db.Prepare(rest)
		statement := strings.TrimSpace(strings.TrimSuffix(strings.TrimSpace(rest[:len(rest)-len(tail)]), ";"))
		if err != nil {
			// no tail on a failure: the statement is the first one of what is left
			if parts := split.Statements(rest, split.Postgres); len(parts) > 0 {
				statement = parts[0]
			}
			emit(&driver.Result{Statement: statement, Rows: [][]*string{}, Affected: -1, Error: message(err),
				ElapsedMs: float64(time.Since(started).Microseconds()) / 1000})
			return
		}
		rest = tail
		if stmt == nil {
			// whitespace or a comment
			continue
		}
		result, err := c.step(stmt, statement, limits)
		stmt.Close()
		result.ElapsedMs = float64(time.Since(started).Microseconds()) / 1000
		if err != nil {
			result.Error = message(err)
		}
		emit(result)
		if err != nil {
			return
		}
	}
}

func (c *conn) step(stmt *sqlite3.Stmt, statement string, limits driver.Limits) (*driver.Result, error) {
	count := stmt.ColumnCount()
	columns := make([]driver.Column, count)
	for i := range columns {
		declared := stmt.ColumnDeclType(i)
		columns[i] = driver.Column{Name: stmt.ColumnName(i), Type: strings.ToLower(declared), Class: class(declared)}
	}
	collector := driver.NewCollector(statement, columns, limits)
	result := collector.Result
	result.HasRows = count > 0

	changesBefore := c.db.TotalChanges()
	for stmt.Step() {
		if collector.Full() {
			// nothing is gained by reading on: the count of a cut result is unknown
			result.Truncated = true
			break
		}
		collector.Add(func(i int) (*string, bool) {
			kind := stmt.ColumnType(i)
			// an expression has no declared type: go by the first values seen
			if columns[i].Class == "" && kind != sqlite3.NULL {
				switch kind {
				case sqlite3.INTEGER, sqlite3.FLOAT:
					columns[i].Class = driver.ClassNumber
				case sqlite3.BLOB:
					columns[i].Class = driver.ClassBinary
				default:
					columns[i].Class = driver.ClassString
				}
			}
			switch kind {
			case sqlite3.NULL:
				return nil, false
			case sqlite3.BLOB:
				return driver.Binary(stmt.ColumnRawBlob(i), limits)
			}
			return driver.Text(stmt.ColumnRawText(i), limits)
		})
	}
	for i := range columns {
		if columns[i].Class == "" {
			columns[i].Class = driver.ClassString
		}
	}
	if err := stmt.Err(); err != nil {
		return result, err
	}
	if !result.HasRows {
		result.Rows = [][]*string{}
		if !stmt.ReadOnly() {
			result.Affected = c.db.TotalChanges() - changesBefore
		}
	}
	return result, nil
}

func (c *conn) Apply(_ context.Context, statements []driver.Statement) error {
	begin, commit, rollback := "BEGIN IMMEDIATE", "COMMIT", "ROLLBACK"
	if !c.db.GetAutocommit() {
		begin = "SAVEPOINT database_apply"
		commit = "RELEASE SAVEPOINT database_apply"
		rollback = "ROLLBACK TO SAVEPOINT database_apply; RELEASE SAVEPOINT database_apply"
	}
	if err := c.db.Exec(begin); err != nil {
		return errors.New(message(err))
	}
	fail := func(err error) error {
		c.db.Exec(rollback)
		return err
	}
	for i, statement := range statements {
		stmt, _, err := c.db.Prepare(statement.SQL)
		if err != nil {
			return fail(errors.New(message(err)))
		}
		if stmt == nil {
			continue
		}
		for j, param := range statement.Params {
			if param == nil {
				err = stmt.BindNull(j + 1)
			} else {
				err = stmt.BindText(j+1, *param)
			}
			if err != nil {
				stmt.Close()
				return fail(errors.New(message(err)))
			}
		}
		before := c.db.TotalChanges()
		err = stmt.Exec()
		stmt.Close()
		if err != nil {
			return fail(errors.New(message(err)))
		}
		if changed := c.db.TotalChanges() - before; statement.Expect >= 0 && changed != statement.Expect {
			return fail(fmt.Errorf("statement %d would change %d rows instead of %d: the row was changed or deleted since it was read",
				i+1, changed, statement.Expect))
		}
	}
	if err := c.db.Exec(commit); err != nil {
		return fail(errors.New(message(err)))
	}
	return nil
}
