// Package postgres talks to PostgreSQL (and what speaks its protocol) through
// pgconn's simple query protocol: the server sends every value as text, the
// same text psql prints, so nothing here has to render a type.
package postgres

import (
	"context"
	"errors"
	"fmt"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"

	"database-engine/internal/driver"
	"database-engine/internal/split"
)

func init() {
	driver.Register(Open, "postgres", "postgresql")
}

type conn struct {
	pg      *pgconn.PgConn
	types   *pgtype.Map
	names   map[uint32]string
	notices []string
}

// connString builds a libpq keyword/value string from the fields.
func connString(p driver.Params) string {
	if p.URL != "" {
		return p.URL
	}
	quote := func(value string) string {
		return "'" + strings.NewReplacer(`\`, `\\`, `'`, `\'`).Replace(value) + "'"
	}
	set := map[string]string{}
	if p.Host != "" {
		set["host"] = p.Host
	} else {
		set["host"] = "127.0.0.1"
	}
	if p.Port != 0 {
		set["port"] = strconv.Itoa(p.Port)
	}
	if p.Username != "" {
		set["user"] = p.Username
	}
	if p.Password != "" {
		set["password"] = p.Password
	}
	if p.Database != "" {
		set["dbname"] = p.Database
	}
	if p.SSL != nil {
		if *p.SSL {
			set["sslmode"] = "require"
		} else {
			set["sslmode"] = "disable"
		}
	}
	for key, value := range p.Options {
		set[key] = value
	}
	keys := make([]string, 0, len(set))
	for key := range set {
		keys = append(keys, key)
	}
	sort.Strings(keys)
	parts := make([]string, 0, len(keys))
	for _, key := range keys {
		parts = append(parts, key+"="+quote(set[key]))
	}
	return strings.Join(parts, " ")
}

// Open connects to a PostgreSQL server.
func Open(ctx context.Context, params driver.Params) (driver.Conn, error) {
	config, err := pgconn.ParseConfig(connString(params))
	if err != nil {
		return nil, err
	}
	if config.RuntimeParams["application_name"] == "" {
		config.RuntimeParams["application_name"] = "nvim-database"
	}
	c := &conn{types: pgtype.NewMap(), names: map[uint32]string{}}
	config.OnNotice = func(_ *pgconn.PgConn, notice *pgconn.Notice) {
		c.notices = append(c.notices, notice.Severity+": "+notice.Message)
	}
	pg, err := pgconn.ConnectConfig(ctx, config)
	if err != nil {
		return nil, err
	}
	c.pg = pg
	return c, nil
}

func (c *conn) Close() error {
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	return c.pg.Close(ctx)
}

func (c *conn) Alive() bool     { return !c.pg.IsClosed() }
func (c *conn) Dedicated() bool { return true }

func (c *conn) TxState() string {
	switch c.pg.TxStatus() {
	case 'I':
		return driver.TxIdle
	case 'T':
		return driver.TxActive
	case 'E':
		return driver.TxFailed
	}
	return driver.TxUnknown
}

// Cancel asks the server to stop the running statement. The connection
// survives: the statement fails with "canceling statement due to user request".
func (c *conn) Cancel() {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	c.pg.CancelRequest(ctx)
}

const queryCanceled = "57014"

// message renders an error the way psql does.
func message(err error, statement string) string {
	var pg *pgconn.PgError
	if !errors.As(err, &pg) {
		return err.Error()
	}
	var b strings.Builder
	fmt.Fprintf(&b, "%s:  %s", pg.Severity, pg.Message)
	if pg.Position > 0 {
		if line, column, text := locate(statement, int(pg.Position)); text != "" {
			prefix := fmt.Sprintf("LINE %d: ", line)
			fmt.Fprintf(&b, "\n%s%s\n%s^", prefix, text, strings.Repeat(" ", len(prefix)+column-1))
		}
	}
	if pg.Detail != "" {
		fmt.Fprintf(&b, "\nDETAIL:  %s", pg.Detail)
	}
	if pg.Hint != "" {
		fmt.Fprintf(&b, "\nHINT:  %s", pg.Hint)
	}
	if pg.Where != "" {
		fmt.Fprintf(&b, "\nCONTEXT:  %s", pg.Where)
	}
	return b.String()
}

// locate turns a 1-based character position into a line number, a 1-based
// column and the text of that line.
func locate(statement string, position int) (line, column int, text string) {
	runes := []rune(statement)
	if position > len(runes) {
		return 0, 0, ""
	}
	line, start := 1, 0
	for i := 0; i < position-1; i++ {
		if runes[i] == '\n' {
			line++
			start = i + 1
		}
	}
	end := start
	for end < len(runes) && runes[end] != '\n' {
		end++
	}
	return line, position - start, string(runes[start:end])
}

func class(name string) string {
	switch name {
	case "int2", "int4", "int8", "float4", "float8", "numeric", "oid", "money", "xid", "cid":
		return driver.ClassNumber
	case "bool":
		return driver.ClassBoolean
	case "date", "time", "timetz", "timestamp", "timestamptz", "interval":
		return driver.ClassDateTime
	case "uuid":
		return driver.ClassUUID
	case "json", "jsonb":
		return driver.ClassJSON
	case "bytea":
		return driver.ClassBinary
	}
	return driver.ClassString
}

// typeName names a type the way psql does: an array is its element type
// followed by [] (the catalog calls it _int4).
func (c *conn) typeName(oid uint32) (string, bool) {
	name, ok := c.names[oid]
	if !ok {
		var t *pgtype.Type
		if t, ok = c.types.TypeForOID(oid); ok {
			name = t.Name
		}
	}
	if ok && strings.HasPrefix(name, "_") {
		name = name[1:] + "[]"
	}
	return name, ok
}

// resolveTypes names the types pgtype does not know (enums, domains,
// extension types) by asking the server, once per type.
func (c *conn) resolveTypes(results []*driver.Result, oids [][]uint32) {
	missing := map[uint32]bool{}
	for _, list := range oids {
		for _, oid := range list {
			if _, ok := c.typeName(oid); !ok {
				missing[oid] = true
			}
		}
	}
	if len(missing) > 0 && c.pg.TxStatus() != 'E' && !c.pg.IsClosed() {
		ids := make([]string, 0, len(missing))
		for oid := range missing {
			ids = append(ids, strconv.FormatUint(uint64(oid), 10))
		}
		query := "select oid, typname from pg_catalog.pg_type where oid in (" + strings.Join(ids, ",") + ")"
		if found, err := c.pg.Exec(context.Background(), query).ReadAll(); err == nil && len(found) == 1 {
			for _, row := range found[0].Rows {
				if oid, err := strconv.ParseUint(string(row[0]), 10, 32); err == nil {
					c.names[uint32(oid)] = string(row[1])
				}
			}
		}
	}
	for i, result := range results {
		for j := range result.Columns {
			if name, ok := c.typeName(oids[i][j]); ok {
				result.Columns[j].Type = name
				result.Columns[j].Class = class(name)
			}
		}
	}
}

func (c *conn) Run(_ context.Context, text string, limits driver.Limits, emit func(*driver.Result)) {
	for _, statement := range split.Statements(text, split.Postgres) {
		if !c.statement(statement, limits, emit) {
			return
		}
	}
}

// statement runs one statement and emits its results (one, unless the server
// saw several statements where the splitter saw one). It reports success.
func (c *conn) statement(statement string, limits driver.Limits, emit func(*driver.Result)) bool {
	started := time.Now()
	c.notices = nil
	// stopping a query early costs the open transaction, so only outside one
	mayCancel := c.pg.TxStatus() == 'I'
	canceled := false

	var results []*driver.Result
	var oids [][]uint32
	var failure error

	multi := c.pg.Exec(context.Background(), statement)
	for multi.NextResult() {
		reader := multi.ResultReader()
		fields := reader.FieldDescriptions()
		columns := make([]driver.Column, len(fields))
		ids := make([]uint32, len(fields))
		for i, field := range fields {
			columns[i] = driver.Column{Name: field.Name, Type: "unknown", Class: driver.ClassString}
			ids[i] = field.DataTypeOID
		}
		collector := driver.NewCollector(statement, columns, limits)
		for reader.NextRow() {
			values := reader.Values()
			collector.Add(func(i int) (*string, bool) {
				if values[i] == nil {
					return nil, false
				}
				return driver.Text(values[i], limits)
			})
			if collector.Full() && mayCancel && !canceled {
				canceled = true
				c.Cancel()
			}
		}
		tag, err := reader.Close()
		result := collector.Result
		result.HasRows = len(fields) > 0
		result.Tag = tag.String()
		if !result.HasRows {
			result.Affected = tag.RowsAffected()
			result.Rows = [][]*string{}
		}
		if err != nil {
			var pg *pgconn.PgError
			if canceled && errors.As(err, &pg) && pg.Code == queryCanceled {
				// our own cancel, once the result was full
				result.Truncated = true
			} else {
				failure = err
			}
		}
		results = append(results, result)
		oids = append(oids, ids)
		if failure != nil {
			break
		}
	}
	if err := multi.Close(); err != nil && failure == nil {
		var pg *pgconn.PgError
		if !(canceled && errors.As(err, &pg) && pg.Code == queryCanceled) {
			failure = err
		}
	}

	if failure != nil {
		// the failing statement always has a result to carry its error
		if len(results) == 0 || results[len(results)-1].HasRows && len(results[len(results)-1].Rows) > 0 {
			results = append(results, &driver.Result{Statement: statement, Rows: [][]*string{}, Affected: -1})
			oids = append(oids, nil)
		}
		results[len(results)-1].Error = message(failure, statement)
	}
	if len(results) == 0 {
		results = append(results, &driver.Result{Statement: statement, Rows: [][]*string{}, Affected: -1})
		oids = append(oids, nil)
	}

	c.resolveTypes(results, oids)
	elapsed := float64(time.Since(started).Microseconds()) / 1000
	for i, result := range results {
		result.ElapsedMs = elapsed
		if i == len(results)-1 {
			result.Notices = c.notices
		}
		emit(result)
	}
	c.notices = nil
	return failure == nil
}

func (c *conn) exec(sql string) error {
	_, err := c.pg.Exec(context.Background(), sql).ReadAll()
	return err
}

func (c *conn) Apply(_ context.Context, statements []driver.Statement) error {
	var begin, commit, rollback string
	switch c.pg.TxStatus() {
	case 'I':
		begin, commit, rollback = "BEGIN", "COMMIT", "ROLLBACK"
	case 'T':
		begin = "SAVEPOINT database_apply"
		commit = "RELEASE SAVEPOINT database_apply"
		rollback = "ROLLBACK TO SAVEPOINT database_apply; RELEASE SAVEPOINT database_apply"
	default:
		return errors.New("the open transaction has failed: roll it back before writing")
	}
	if err := c.exec(begin); err != nil {
		return err
	}
	for i, statement := range statements {
		values := make([][]byte, len(statement.Params))
		for j, param := range statement.Params {
			if param != nil {
				values[j] = []byte(*param)
			}
		}
		tag, err := c.pg.ExecParams(context.Background(), statement.SQL, values, nil, nil, nil).Close()
		if err == nil && statement.Expect >= 0 && tag.RowsAffected() != statement.Expect {
			err = fmt.Errorf("statement %d would change %d rows instead of %d: the row was changed or deleted since it was read",
				i+1, tag.RowsAffected(), statement.Expect)
		} else if err != nil {
			err = errors.New(message(err, statement.SQL))
		}
		if err != nil {
			c.exec(rollback)
			return err
		}
	}
	return c.exec(commit)
}
