package split

import (
	"reflect"
	"testing"
)

func TestStatements(t *testing.T) {
	cases := []struct {
		name    string
		dialect Dialect
		script  string
		want    []string
	}{
		{"one, no semicolon", Postgres, "select 1", []string{"select 1"}},
		{"two", Postgres, "select 1; select 2;", []string{"select 1", "select 2"}},
		{"empty statements dropped", Postgres, ";;select 1;;\n;", []string{"select 1"}},
		{"comment only dropped", Postgres, "select 1;\n-- done\n/* really */", []string{"select 1"}},
		{"semicolon in a string", Postgres, "select 'a;b'; select 2", []string{"select 'a;b'", "select 2"}},
		{"doubled quote", Postgres, "select 'it''s;'; select 2", []string{"select 'it''s;'", "select 2"}},
		{"quoted identifier", Postgres, `select "a;b" from t; select 2`, []string{`select "a;b" from t`, "select 2"}},
		{"line comment", Postgres, "select 1 -- one; two\n; select 2", []string{"select 1 -- one; two", "select 2"}},
		{"block comment", Postgres, "select /* a; b */ 1; select 2", []string{"select /* a; b */ 1", "select 2"}},
		{"dollar quote", Postgres, "do $$ begin perform 1; end $$; select 2", []string{"do $$ begin perform 1; end $$", "select 2"}},
		{"tagged dollar quote", Postgres, "select $f$ a; $$ b; $f$; select 2", []string{"select $f$ a; $$ b; $f$", "select 2"}},
		{"parameter is not a dollar quote", Postgres, "select $1; select $2", []string{"select $1", "select $2"}},
		{"backslash is plain in postgres", Postgres, `select 'a\'; select 2`, []string{`select 'a\'`, "select 2"}},
		{"E string escapes in postgres", Postgres, `select E'a\';b'; select 2`, []string{`select E'a\';b'`, "select 2"}},
		{"backslash escapes in mysql", MySQL, `select 'a\';b'; select 2`, []string{`select 'a\';b'`, "select 2"}},
		{"backtick identifier", MySQL, "select `a;b` from t; select 2", []string{"select `a;b` from t", "select 2"}},
		{"hash comment", MySQL, "select 1 # one; two\n; select 2", []string{"select 1 # one; two", "select 2"}},
		{
			"trigger body", MySQL,
			"create trigger t before insert on a for each row begin set new.x = 1; set new.y = 2; end; select 2",
			[]string{"create trigger t before insert on a for each row begin set new.x = 1; set new.y = 2; end", "select 2"},
		},
		{
			"procedure with if and case", MySQL,
			"create procedure p() begin if 1 then select 1; end if; case when 1 then select 2; end case; end; select 3",
			[]string{"create procedure p() begin if 1 then select 1; end if; case when 1 then select 2; end case; end", "select 3"},
		},
		{
			"transaction block is not a stored program", Postgres,
			"begin; update t set a = 1; commit;",
			[]string{"begin", "update t set a = 1", "commit"},
		},
		{
			"case expression outside a stored program", Postgres,
			"select case when a then 1 else 2 end from t; select 2",
			[]string{"select case when a then 1 else 2 end from t", "select 2"},
		},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			got := Statements(c.script, c.dialect)
			if !reflect.DeepEqual(got, c.want) {
				t.Errorf("Statements(%q)\n got: %q\nwant: %q", c.script, got, c.want)
			}
		})
	}
}
