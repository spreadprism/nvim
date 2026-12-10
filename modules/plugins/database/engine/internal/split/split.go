// Package split cuts a script into its statements, so each one can be run,
// timed and reported on its own.
package split

import (
	"strings"
	"unicode"
)

// Dialect selects the lexical rules that differ between databases.
type Dialect int

const (
	Postgres Dialect = iota
	MySQL
)

// Statements returns the statements of script, in order, without their
// terminating semicolon. Empty statements and comment-only text are dropped.
func Statements(script string, dialect Dialect) []string {
	var out []string
	start := 0
	// depth of BEGIN ... END / CASE ... END inside a stored program body
	depth := 0
	compound := false
	// first words of the statement, to recognise a stored program
	var words []string
	flush := func(end int) {
		text := strings.TrimSpace(script[start:end])
		if hasCode(text, dialect) {
			out = append(out, text)
		}
		depth, compound, words = 0, false, nil
	}

	i := 0
	for i < len(script) {
		c := script[i]
		switch {
		case c == '-' && i+1 < len(script) && script[i+1] == '-':
			i = lineEnd(script, i)
		case c == '#' && dialect == MySQL:
			i = lineEnd(script, i)
		case c == '/' && i+1 < len(script) && script[i+1] == '*':
			i = blockEnd(script, i)
		case c == '\'':
			i = quoted(script, i, '\'', backslashEscapes(script, i, dialect))
		case c == '"':
			i = quoted(script, i, '"', dialect == MySQL)
		case c == '`' && dialect == MySQL:
			i = quoted(script, i, '`', false)
		case c == '$' && dialect == Postgres:
			if end, ok := dollarQuoted(script, i); ok {
				i = end
			} else {
				i++
			}
		case c == ';':
			if compound && depth > 0 {
				i++
				continue
			}
			flush(i)
			i++
			start = i
		case isWordStart(c):
			j := i
			for j < len(script) && isWordChar(script[j]) {
				j++
			}
			word := strings.ToUpper(script[i:j])
			if len(words) < 8 {
				words = append(words, word)
				compound = isCompound(words, dialect)
			}
			if compound {
				switch word {
				case "BEGIN", "CASE":
					depth++
				case "END":
					// END IF / END LOOP ... close a block that was never
					// counted; END CASE closes the CASE that was. Either way
					// the word after END is part of it, not an opener.
					next, after := nextWord(script, j)
					switch next {
					case "IF", "LOOP", "WHILE", "REPEAT":
						j = after
					case "CASE":
						j = after
						fallthrough
					default:
						if depth > 0 {
							depth--
						}
					}
				}
			}
			i = j
		default:
			i++
		}
	}
	flush(len(script))
	return out
}

// isCompound: does the statement define a stored program, whose body holds
// semicolons of its own? (PostgreSQL bodies are dollar-quoted strings and need
// nothing here, except the SQL-standard BEGIN ATOMIC form.)
func isCompound(words []string, dialect Dialect) bool {
	if len(words) < 2 || words[0] != "CREATE" {
		return false
	}
	for _, word := range words[1:] {
		switch word {
		case "TRIGGER", "PROCEDURE", "FUNCTION", "EVENT":
			return true
		case "TABLE", "VIEW", "INDEX", "DATABASE", "SCHEMA", "SEQUENCE", "TYPE", "USER", "ROLE":
			return false
		}
	}
	return false
}

func hasCode(text string, dialect Dialect) bool {
	i := 0
	for i < len(text) {
		c := text[i]
		switch {
		case unicode.IsSpace(rune(c)):
			i++
		case c == '-' && i+1 < len(text) && text[i+1] == '-':
			i = lineEnd(text, i)
		case c == '#' && dialect == MySQL:
			i = lineEnd(text, i)
		case c == '/' && i+1 < len(text) && text[i+1] == '*':
			i = blockEnd(text, i)
		default:
			return true
		}
	}
	return false
}

func lineEnd(s string, i int) int {
	if n := strings.IndexByte(s[i:], '\n'); n >= 0 {
		return i + n + 1
	}
	return len(s)
}

func blockEnd(s string, i int) int {
	if n := strings.Index(s[i+2:], "*/"); n >= 0 {
		return i + 2 + n + 2
	}
	return len(s)
}

// quoted returns the index after the string starting at i. A doubled quote is
// an escaped quote; with escapes, so is a backslash followed by any character.
func quoted(s string, i int, quote byte, escapes bool) int {
	i++
	for i < len(s) {
		switch {
		case escapes && s[i] == '\\' && i+1 < len(s):
			i += 2
		case s[i] == quote:
			if i+1 < len(s) && s[i+1] == quote {
				i += 2
				continue
			}
			return i + 1
		default:
			i++
		}
	}
	return len(s)
}

// backslashEscapes: MySQL strings always take backslash escapes, PostgreSQL
// ones only in the E'...' form.
func backslashEscapes(s string, i int, dialect Dialect) bool {
	if dialect == MySQL {
		return true
	}
	return i > 0 && (s[i-1] == 'E' || s[i-1] == 'e') && (i < 2 || !isWordChar(s[i-2]))
}

// dollarQuoted returns the index after a $tag$ ... $tag$ string starting at i.
func dollarQuoted(s string, i int) (int, bool) {
	// a `$` inside an identifier (a$b) or a parameter ($1) opens nothing
	if i > 0 && isWordChar(s[i-1]) {
		return 0, false
	}
	j := i + 1
	for j < len(s) && (isWordChar(s[j]) && !(j == i+1 && s[j] >= '0' && s[j] <= '9')) {
		j++
	}
	if j >= len(s) || s[j] != '$' {
		return 0, false
	}
	tag := s[i : j+1]
	end := strings.Index(s[j+1:], tag)
	if end < 0 {
		return len(s), true
	}
	return j + 1 + end + len(tag), true
}

// nextWord returns the word after i, upper-cased, and the index after it.
func nextWord(s string, i int) (string, int) {
	for i < len(s) && unicode.IsSpace(rune(s[i])) {
		i++
	}
	j := i
	for j < len(s) && isWordChar(s[j]) {
		j++
	}
	return strings.ToUpper(s[i:j]), j
}

func isWordStart(c byte) bool {
	return c == '_' || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c >= 0x80
}

func isWordChar(c byte) bool {
	return isWordStart(c) || (c >= '0' && c <= '9')
}
