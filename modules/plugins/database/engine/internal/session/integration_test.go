//go:build integration

// Integration tests: the engine driven through its protocol, against the
// databases of test/compose.yaml (`just test-db-integration`). SQLite needs no
// server and always runs.
package session_test

import (
	"bufio"
	"encoding/json"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"database-engine/internal/rpc"
	"database-engine/internal/session"

	_ "database-engine/internal/engines/mysql"
	_ "database-engine/internal/engines/postgres"
	_ "database-engine/internal/engines/sqlite"
)

type result struct {
	Statement string `json:"statement"`
	Columns   []struct {
		Name, Type, Class string
	} `json:"columns"`
	Rows      [][]*string `json:"rows"`
	HasRows   bool        `json:"has_rows"`
	Total     int64       `json:"total"`
	Stored    int         `json:"stored"`
	Affected  int64       `json:"affected"`
	Truncated bool        `json:"truncated"`
	Cut       [][2]int    `json:"cut"`
	Error     string      `json:"error"`
}

type done struct {
	Results int    `json:"results"`
	Tx      string `json:"tx"`
	Alive   bool   `json:"alive"`
	Error   string `json:"error"`
}

type message struct {
	ID     *int64          `json:"id"`
	Method string          `json:"method"`
	Params json.RawMessage `json:"params"`
	Result json.RawMessage `json:"result"`
	Error  *string         `json:"error"`
}

// client is the editor's side of the protocol.
type client struct {
	t   *testing.T
	in  io.WriteCloser
	out *bufio.Reader
	id  int64
}

func start(t *testing.T) *client {
	t.Helper()
	requests, in := io.Pipe()
	out, replies := io.Pipe()
	server := rpc.NewServer(replies)
	manager := session.NewManager()
	manager.Register(server)
	go func() {
		server.Serve(requests)
		manager.CloseAll()
		replies.Close()
	}()
	c := &client{t: t, in: in, out: bufio.NewReader(out)}
	t.Cleanup(func() { in.Close() })
	return c
}

func (c *client) send(method string, params any) int64 {
	c.t.Helper()
	c.id++
	data, err := json.Marshal(map[string]any{"id": c.id, "method": method, "params": params})
	if err != nil {
		c.t.Fatal(err)
	}
	if _, err := c.in.Write(append(data, '\n')); err != nil {
		c.t.Fatal(err)
	}
	return c.id
}

// wait reads until the reply to id, returning it and the notifications before it.
func (c *client) wait(id int64) (message, []message) {
	c.t.Helper()
	var notes []message
	for {
		line, err := c.out.ReadBytes('\n')
		if err != nil {
			c.t.Fatalf("engine closed: %v", err)
		}
		var m message
		if err := json.Unmarshal(line, &m); err != nil {
			c.t.Fatalf("bad message %q: %v", line, err)
		}
		if m.ID != nil && *m.ID == id {
			return m, notes
		}
		notes = append(notes, m)
	}
}

func (c *client) call(method string, params any) (message, []message) {
	c.t.Helper()
	return c.wait(c.send(method, params))
}

func (c *client) open(params map[string]any) string {
	c.t.Helper()
	reply, _ := c.call("open", params)
	if reply.Error != nil {
		c.t.Fatalf("open: %s", *reply.Error)
	}
	var opened struct{ Session string }
	json.Unmarshal(reply.Result, &opened)
	return opened.Session
}

func (c *client) run(session, text string, extra map[string]any) (done, []result) {
	c.t.Helper()
	params := map[string]any{"session": session, "text": text}
	for key, value := range extra {
		params[key] = value
	}
	reply, notes := c.call("run", params)
	if reply.Error != nil {
		c.t.Fatalf("run %q: %s", text, *reply.Error)
	}
	var d done
	json.Unmarshal(reply.Result, &d)
	var results []result
	for _, note := range notes {
		if note.Method == "result" {
			var r result
			if err := json.Unmarshal(note.Params, &r); err != nil {
				c.t.Fatal(err)
			}
			results = append(results, r)
		}
	}
	return d, results
}

func (c *client) apply(session, sql string, expect int, params ...any) *string {
	c.t.Helper()
	reply, _ := c.call("apply", map[string]any{"session": session, "statements": []map[string]any{
		{"sql": sql, "params": params, "expect": expect},
	}})
	return reply.Error
}

func cell(value *string) string {
	if value == nil {
		return "<NULL>"
	}
	return *value
}

func row(cells []*string) string {
	parts := make([]string, len(cells))
	for i, value := range cells {
		parts[i] = cell(value)
	}
	return strings.Join(parts, "|")
}

// dialect is what differs between the databases under test.
type dialect struct {
	name   string
	params map[string]any
	// placeholder of the n-th parameter
	placeholder func(n int) string
	create      string
	sleep       string
	// many yields n rows
	many func(n int) string
	// begin opens a transaction
	begin string
}

func dialects(t *testing.T) []dialect {
	var list []dialect
	question := func(int) string { return "?" }
	list = append(list, dialect{
		name:        "sqlite",
		params:      map[string]any{"type": "sqlite", "path": filepath.Join(t.TempDir(), "test.db")},
		placeholder: question,
		create:      "create table eng_t (id integer primary key, name text, score numeric)",
		many: func(n int) string {
			return "with recursive g(n) as (select 1 union all select n + 1 from g where n < " + itoa(n) + ") select n from g"
		},
		begin: "begin",
	})
	if os.Getenv("DATABASE_TEST_POSTGRES") != "" {
		list = append(list, dialect{
			name: "postgres",
			params: map[string]any{"type": "postgres", "host": "127.0.0.1", "port": 5432,
				"username": "postgres", "password": "postgres"},
			placeholder: func(n int) string { return "$" + itoa(n) },
			create:      "create table eng_t (id serial primary key, name text, score numeric(10,2))",
			sleep:       "select pg_sleep(30)",
			many:        func(n int) string { return "select g from generate_series(1, " + itoa(n) + ") g" },
			begin:       "begin",
		})
	}
	if os.Getenv("DATABASE_TEST_MYSQL") != "" {
		list = append(list, dialect{
			name: "mysql",
			params: map[string]any{"type": "mysql", "host": "127.0.0.1", "port": 3306,
				"username": "root", "password": "root", "db": "testdb"},
			placeholder: question,
			create:      "create table eng_t (id int auto_increment primary key, name varchar(20), score decimal(10,2))",
			sleep:       "select sleep(30)",
			many: func(n int) string {
				return "with recursive g(n) as (select 1 union all select n + 1 from g where n < " + itoa(n) + ") select n from g"
			},
			begin: "start transaction",
		})
	}
	return list
}

func itoa(n int) string {
	data, _ := json.Marshal(n)
	return string(data)
}

func TestEngine(t *testing.T) {
	for _, d := range dialects(t) {
		t.Run(d.name, func(t *testing.T) {
			c := start(t)
			s := c.open(d.params)
			c.run(s, "drop table if exists eng_t", nil)
			t.Cleanup(func() { c.run(s, "rollback; drop table if exists eng_t", nil) })

			t.Run("one result per statement, NULL is not an empty string", func(t *testing.T) {
				reply, results := c.run(s, d.create+";\n"+
					"insert into eng_t (name, score) values ('ada', 1.5), (NULL, NULL), ('', 0), ('NULL', 2);\n"+
					"-- a comment; with a semicolon\n"+
					"select name from eng_t order by id; select 'a;b' as s", map[string]any{"page_size": 3})
				if reply.Error != "" || len(results) != 4 {
					t.Fatalf("error %q, %d results", reply.Error, len(results))
				}
				if results[1].Affected != 4 || results[1].HasRows {
					t.Errorf("insert: affected %d, has rows %v", results[1].Affected, results[1].HasRows)
				}
				names := results[2]
				if names.Stored != 4 || len(names.Rows) != 3 {
					t.Fatalf("stored %d, first page %d rows", names.Stored, len(names.Rows))
				}
				if got := cell(names.Rows[0][0]) + "," + cell(names.Rows[1][0]) + "," + cell(names.Rows[2][0]); got != "ada,<NULL>," {
					t.Errorf("names: %s", got)
				}
				if cell(results[3].Rows[0][0]) != "a;b" {
					t.Errorf("string with a semicolon: %s", row(results[3].Rows[0]))
				}

				// the page after the first: the string 'NULL' is a string
				page, _ := c.call("rows", map[string]any{"session": s, "result": 2, "offset": 3, "limit": 3})
				var rest struct{ Rows [][]*string }
				json.Unmarshal(page.Result, &rest)
				if len(rest.Rows) != 1 || cell(rest.Rows[0][0]) != "NULL" {
					t.Errorf("second page: %v", rest.Rows)
				}
			})

			t.Run("a run stops at the first error", func(t *testing.T) {
				reply, results := c.run(s, "select 1; select * from eng_nope; select 2", nil)
				if len(results) != 2 || results[1].Error == "" || reply.Error == "" {
					t.Fatalf("%d results, error %q", len(results), reply.Error)
				}
				if results[1].Statement != "select * from eng_nope" {
					t.Errorf("failing statement: %q", results[1].Statement)
				}
			})

			t.Run("a transaction spans runs and apply stays inside it", func(t *testing.T) {
				reply, _ := c.run(s, d.begin+"; update eng_t set name = 'x' where id = 1", nil)
				if reply.Tx != "active" {
					t.Fatalf("tx after begin: %s", reply.Tx)
				}
				update := "update eng_t set score = " + d.placeholder(1) + " where id = " + d.placeholder(2)
				if err := c.apply(s, update, 1, "9.5", "1"); err != nil {
					t.Fatalf("apply: %s", *err)
				}
				// writing the value the row already has still finds its row
				if err := c.apply(s, update, 1, "9.5", "1"); err != nil {
					t.Errorf("apply of an unchanged value: %s", *err)
				}
				if err := c.apply(s, update, 1, nil, "999"); err == nil || !strings.Contains(*err, "0 rows instead of 1") {
					t.Errorf("apply on a missing row: %v", err)
				}
				reply, results := c.run(s, "select name, score from eng_t where id = 1", nil)
				if reply.Tx != "active" {
					t.Errorf("tx after apply: %s", reply.Tx)
				}
				if got := row(results[0].Rows[0]); !strings.HasPrefix(got, "x|9.5") {
					t.Errorf("inside the transaction: %s", got)
				}
				reply, results = c.run(s, "rollback; select name, score from eng_t where id = 1", nil)
				if got := row(results[1].Rows[0]); reply.Tx != "idle" || !strings.HasPrefix(got, "ada|1.5") {
					t.Errorf("after rollback: tx %s, row %s", reply.Tx, got)
				}
			})

			t.Run("apply outside a transaction commits, or writes nothing", func(t *testing.T) {
				update := "update eng_t set name = " + d.placeholder(1) + " where id = " + d.placeholder(2)
				reply, _ := c.call("apply", map[string]any{"session": s, "statements": []map[string]any{
					{"sql": update, "params": []any{"first", "1"}, "expect": 1},
					{"sql": update, "params": []any{"second", "999"}, "expect": 1},
				}})
				if reply.Error == nil {
					t.Fatal("a statement missing its row was accepted")
				}
				_, results := c.run(s, "select name from eng_t where id = 1", nil)
				if cell(results[0].Rows[0][0]) != "ada" {
					t.Errorf("a failed apply wrote: %s", cell(results[0].Rows[0][0]))
				}
				if err := c.apply(s, update, 1, "grace", "1"); err != nil {
					t.Fatal(*err)
				}
				done, results := c.run(s, "select name from eng_t where id = 1", nil)
				if cell(results[0].Rows[0][0]) != "grace" || done.Tx != "idle" {
					t.Errorf("after apply: %s, tx %s", cell(results[0].Rows[0][0]), done.Tx)
				}
			})

			t.Run("results are cut at max_rows and cells at max_cell", func(t *testing.T) {
				if d.name == "mysql" {
					c.run(s, "set session cte_max_recursion_depth = 100000", nil)
				}
				reply, results := c.run(s, d.many(50000), map[string]any{"max_rows": 100, "page_size": 10})
				if reply.Error != "" || !results[0].Truncated || results[0].Stored != 100 || len(results[0].Rows) != 10 {
					t.Errorf("error %q truncated %v stored %d page %d", reply.Error, results[0].Truncated, results[0].Stored, len(results[0].Rows))
				}
				// the connection is usable right after
				_, results = c.run(s, "select 'ééééé' as wide, 'ok'", map[string]any{"max_cell": 5})
				if got := row(results[0].Rows[0]); got != "éé|ok" || len(results[0].Cut) != 1 {
					t.Errorf("cut cell: %s, marks %v", got, results[0].Cut)
				}
			})

			t.Run("the editor's own queries use another connection", func(t *testing.T) {
				c.run(s, d.begin+"; update eng_t set name = 'hidden' where id = 1", nil)
				reply, _ := c.call("query", map[string]any{"session": s, "text": "select name from eng_t where id = 1"})
				var answer struct{ Results []result }
				json.Unmarshal(reply.Result, &answer)
				if reply.Error != nil || len(answer.Results) != 1 || cell(answer.Results[0].Rows[0][0]) == "hidden" {
					t.Errorf("meta query saw the open transaction: %v %s", reply.Error, reply.Result)
				}
				c.run(s, "rollback", nil)
			})

			if d.sleep != "" {
				t.Run("cancel stops the statement and keeps the connection", func(t *testing.T) {
					id := c.send("run", map[string]any{"session": s, "text": d.sleep + "; select 'after'"})
					time.Sleep(300 * time.Millisecond)
					started := time.Now()
					c.send("cancel", map[string]any{"session": s})
					c.wait(id)
					if took := time.Since(started); took > 5*time.Second {
						t.Errorf("cancel took %s", took)
					}
					reply, results := c.run(s, "select 'alive'", nil)
					if !reply.Alive || len(results) != 1 || cell(results[0].Rows[0][0]) != "alive" {
						t.Errorf("after cancel: alive %v, %d results", reply.Alive, len(results))
					}
				})
			}
		})
	}
}

func TestOpenFailure(t *testing.T) {
	c := start(t)
	reply, _ := c.call("open", map[string]any{"type": "nope"})
	if reply.Error == nil || !strings.Contains(*reply.Error, "unsupported database type") {
		t.Errorf("unknown type: %v", reply.Error)
	}
	reply, _ = c.call("run", map[string]any{"session": "s999", "text": "select 1"})
	if reply.Error == nil {
		t.Error("a run on a missing session was accepted")
	}
}
