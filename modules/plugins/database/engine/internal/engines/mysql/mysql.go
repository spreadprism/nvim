// Package mysql talks to MySQL and MariaDB through go-mysql's client, which
// (unlike database/sql drivers) exposes the server status flags, so an open
// transaction is known and not guessed.
package mysql

import (
	"context"
	"errors"
	"fmt"
	"math/big"
	"net"
	"net/url"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/go-mysql-org/go-mysql/client"
	my "github.com/go-mysql-org/go-mysql/mysql"

	"database-engine/internal/driver"
	"database-engine/internal/split"
)

func init() {
	driver.Register(Open, "mysql", "mariadb")
}

type conn struct {
	db     *client.Conn
	params target

	mu   sync.Mutex
	dead bool
}

// target is where and how to connect, from the fields or from a URL.
type target struct {
	addr, user, password, database string
	ssl                            bool
}

func resolve(p driver.Params) (target, error) {
	t := target{user: p.Username, password: p.Password, database: p.Database}
	host, port := p.Host, p.Port
	if p.URL != "" {
		u, err := url.Parse(p.URL)
		if err != nil {
			return t, err
		}
		host = u.Hostname()
		if u.Port() != "" {
			port, _ = strconv.Atoi(u.Port())
		}
		if u.User != nil {
			t.user = u.User.Username()
			t.password, _ = u.User.Password()
		}
		t.database = strings.TrimPrefix(u.Path, "/")
		query := u.Query()
		switch strings.ToLower(query.Get("ssl-mode")) {
		case "required", "verify_ca", "verify_identity", "preferred":
			t.ssl = true
		}
		if query.Get("ssl") == "1" || query.Get("ssl") == "true" {
			t.ssl = true
		}
	}
	if p.SSL != nil {
		t.ssl = *p.SSL
	}
	if host == "" {
		host = "127.0.0.1"
	}
	if strings.HasPrefix(host, "/") {
		// a unix socket
		t.addr = host
	} else {
		if port == 0 {
			port = 3306
		}
		t.addr = net.JoinHostPort(host, strconv.Itoa(port))
	}
	return t, nil
}

func dial(ctx context.Context, t target) (*client.Conn, error) {
	options := []client.Option{
		// rows matched, not rows changed: an UPDATE writing the value a row
		// already holds still has to count as having found its row
		func(c *client.Conn) error { return c.SetCapability(my.CLIENT_FOUND_ROWS) },
	}
	if t.ssl {
		options = append(options, func(c *client.Conn) error {
			c.UseSSL(true)
			return nil
		})
	}
	return client.ConnectWithContext(ctx, t.addr, t.user, t.password, t.database, 15*time.Second, options...)
}

// Open connects to a MySQL or MariaDB server.
func Open(ctx context.Context, params driver.Params) (driver.Conn, error) {
	t, err := resolve(params)
	if err != nil {
		return nil, err
	}
	db, err := dial(ctx, t)
	if err != nil {
		return nil, errors.New(message(err))
	}
	return &conn{db: db, params: t}, nil
}

func (c *conn) Close() error    { return c.db.Close() }
func (c *conn) Dedicated() bool { return true }

func (c *conn) Alive() bool {
	c.mu.Lock()
	defer c.mu.Unlock()
	return !c.dead
}

func (c *conn) TxState() string {
	if c.db.IsInTransaction() {
		return driver.TxActive
	}
	return driver.TxIdle
}

// Cancel stops the running statement with KILL QUERY from a connection of its
// own: the protocol has no other way, and the session's connection survives.
func (c *conn) Cancel() {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	side, err := dial(ctx, c.params)
	if err != nil {
		return
	}
	defer side.Close()
	side.Execute("KILL QUERY " + strconv.FormatUint(uint64(c.db.GetConnectionID()), 10))
}

// message renders an error the way the mysql client does.
func message(err error) string {
	var server *my.MyError
	if errors.As(err, &server) {
		return fmt.Sprintf("ERROR %d (%s): %s", server.Code, server.State, server.Message)
	}
	return "ERROR: " + err.Error()
}

// check marks the connection unusable after an error that did not come from
// the server as an answer (a dropped socket, a protocol failure).
func (c *conn) check(err error) {
	var server *my.MyError
	if err != nil && !errors.As(err, &server) {
		c.mu.Lock()
		c.dead = true
		c.mu.Unlock()
	}
}

const binaryCharset = 63

// describe names a column's type and class from its protocol description.
func describe(field *my.Field) (name, class string) {
	unsigned := field.Flag&my.UNSIGNED_FLAG != 0
	binary := field.Charset == binaryCharset
	text := func(textual, bytes string) (string, string) {
		if binary {
			return bytes, driver.ClassBinary
		}
		return textual, driver.ClassString
	}
	number := func(name string) (string, string) {
		if unsigned {
			name += " unsigned"
		}
		return name, driver.ClassNumber
	}
	switch field.Type {
	case my.MYSQL_TYPE_TINY:
		return number("tinyint")
	case my.MYSQL_TYPE_SHORT:
		return number("smallint")
	case my.MYSQL_TYPE_INT24:
		return number("mediumint")
	case my.MYSQL_TYPE_LONG:
		return number("int")
	case my.MYSQL_TYPE_LONGLONG:
		return number("bigint")
	case my.MYSQL_TYPE_FLOAT:
		return number("float")
	case my.MYSQL_TYPE_DOUBLE:
		return number("double")
	case my.MYSQL_TYPE_DECIMAL, my.MYSQL_TYPE_NEWDECIMAL:
		return number("decimal")
	case my.MYSQL_TYPE_YEAR:
		return "year", driver.ClassNumber
	case my.MYSQL_TYPE_BIT:
		return "bit", driver.ClassNumber
	case my.MYSQL_TYPE_DATE, my.MYSQL_TYPE_NEWDATE:
		return "date", driver.ClassDateTime
	case my.MYSQL_TYPE_TIME, my.MYSQL_TYPE_TIME2:
		return "time", driver.ClassDateTime
	case my.MYSQL_TYPE_DATETIME, my.MYSQL_TYPE_DATETIME2:
		return "datetime", driver.ClassDateTime
	case my.MYSQL_TYPE_TIMESTAMP, my.MYSQL_TYPE_TIMESTAMP2:
		return "timestamp", driver.ClassDateTime
	case my.MYSQL_TYPE_JSON:
		return "json", driver.ClassJSON
	case my.MYSQL_TYPE_ENUM:
		return "enum", driver.ClassString
	case my.MYSQL_TYPE_SET:
		return "set", driver.ClassString
	case my.MYSQL_TYPE_GEOMETRY:
		return "geometry", driver.ClassBinary
	case my.MYSQL_TYPE_NULL:
		return "null", driver.ClassString
	case my.MYSQL_TYPE_TINY_BLOB, my.MYSQL_TYPE_MEDIUM_BLOB, my.MYSQL_TYPE_LONG_BLOB, my.MYSQL_TYPE_BLOB:
		return text("text", "blob")
	case my.MYSQL_TYPE_VARCHAR, my.MYSQL_TYPE_VAR_STRING:
		if field.Flag&my.ENUM_FLAG != 0 {
			return "enum", driver.ClassString
		}
		if field.Flag&my.SET_FLAG != 0 {
			return "set", driver.ClassString
		}
		return text("varchar", "varbinary")
	case my.MYSQL_TYPE_STRING:
		if field.Flag&my.ENUM_FLAG != 0 {
			return "enum", driver.ClassString
		}
		if field.Flag&my.SET_FLAG != 0 {
			return "set", driver.ClassString
		}
		return text("char", "binary")
	}
	return "unknown", driver.ClassString
}

func (c *conn) Run(_ context.Context, text string, limits driver.Limits, emit func(*driver.Result)) {
	for _, statement := range split.Statements(text, split.MySQL) {
		started := time.Now()
		result, err := c.statement(statement, limits)
		result.ElapsedMs = float64(time.Since(started).Microseconds()) / 1000
		if err != nil {
			c.check(err)
			result.Error = message(err)
		}
		emit(result)
		if err != nil {
			return
		}
	}
}

func (c *conn) statement(statement string, limits driver.Limits) (*driver.Result, error) {
	empty := &driver.Result{Statement: statement, Rows: [][]*string{}, Affected: -1}
	var collector *driver.Collector
	var fields []*my.Field
	classes := []string{}

	var answer my.Result
	err := c.db.ExecuteSelectStreaming(statement, &answer,
		func(row []my.FieldValue) error {
			collector.Add(func(i int) (*string, bool) {
				value := &row[i]
				switch value.Type {
				case my.FieldValueTypeNull:
					return nil, false
				case my.FieldValueTypeUnsigned:
					text := strconv.FormatUint(value.AsUint64(), 10)
					return &text, false
				case my.FieldValueTypeSigned:
					text := strconv.FormatInt(value.AsInt64(), 10)
					return &text, false
				case my.FieldValueTypeFloat:
					text := strconv.FormatFloat(value.AsFloat64(), 'g', -1, 64)
					return &text, false
				}
				bytes := value.AsString()
				switch {
				case fields[i].Type == my.MYSQL_TYPE_BIT:
					text := new(big.Int).SetBytes(bytes).String()
					return &text, false
				case classes[i] == driver.ClassBinary:
					return driver.Binary(bytes, limits)
				}
				return driver.Text(bytes, limits)
			})
			return nil
		},
		func(result *my.Result) error {
			fields = result.Fields
			columns := make([]driver.Column, len(fields))
			classes = make([]string, len(fields))
			for i, field := range fields {
				name, class := describe(field)
				columns[i] = driver.Column{Name: string(field.Name), Type: name, Class: class}
				classes[i] = class
			}
			collector = driver.NewCollector(statement, columns, limits)
			return nil
		})
	if err != nil {
		if collector != nil {
			return collector.Result, err
		}
		return empty, err
	}
	if collector == nil {
		// no rows: an OK packet
		empty.Affected = int64(answer.AffectedRows)
		return empty, nil
	}
	return collector.Result, nil
}

func (c *conn) exec(sql string) error {
	_, err := c.db.Execute(sql)
	c.check(err)
	return err
}

func (c *conn) Apply(_ context.Context, statements []driver.Statement) error {
	begin, commit, rollback := "START TRANSACTION", "COMMIT", []string{"ROLLBACK"}
	if c.db.IsInTransaction() {
		begin = "SAVEPOINT database_apply"
		commit = "RELEASE SAVEPOINT database_apply"
		rollback = []string{"ROLLBACK TO SAVEPOINT database_apply", "RELEASE SAVEPOINT database_apply"}
	}
	if err := c.exec(begin); err != nil {
		return errors.New(message(err))
	}
	fail := func(err error) error {
		for _, sql := range rollback {
			c.exec(sql)
		}
		return err
	}
	for i, statement := range statements {
		args := make([]any, len(statement.Params))
		for j, param := range statement.Params {
			if param != nil {
				args[j] = *param
			}
		}
		result, err := c.db.Execute(statement.SQL, args...)
		if err != nil {
			c.check(err)
			return fail(errors.New(message(err)))
		}
		if changed := int64(result.AffectedRows); statement.Expect >= 0 && changed != statement.Expect {
			return fail(fmt.Errorf("statement %d would change %d rows instead of %d: the row was changed or deleted since it was read",
				i+1, changed, statement.Expect))
		}
	}
	if err := c.exec(commit); err != nil {
		return fail(errors.New(message(err)))
	}
	return nil
}
