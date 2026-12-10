# Database client: plan

Plan only, nothing here is implemented.

A database workbench that is part of this config, named `database`: the dbab frontend (the
fork, `spreadprism/dbab` branch `new_features`, commit `7145de9`) copied in and renamed, on top
of a new backend, a small Go program that holds real database connections. No vim-dadbod, no
`psql` / `mariadb` / `sqlite3` command-line clients.

## Goal

- The workbench looks and behaves like dbab does today: same layout, sidebar, query tabs, result
  grid, history, editing, hooks, keymaps, highlight groups.
- Queries go through one long-running engine process instead of one CLI process per query.
- PostgreSQL, MySQL / MariaDB, SQLite and Redis.
- Connections come from `db.connection(...)` in a `.nvim.lua`, as now.

## Decisions

| # | Question | Decision |
|---|----------|----------|
| 1 | How queries run | A helper program in Go ("the engine"), built by nix, one process per neovim |
| 2 | Databases | PostgreSQL, MySQL / MariaDB, SQLite, Redis |
| 3 | Frontend | The dbab workbench, matched |
| 4 | Editing results | As dbab does it: edit cells in the grid, `:w`, confirm, apply |
| 5 | Where the code lives | In this repo, as a self-contained tree (`lua/` + `engine/` under `modules/plugins/database/`) that could be split into its own repository later |
| 6 | How the frontend is matched | The fork's Lua is copied in and adapted file by file (MIT, upstream copyright kept), not rewritten from screenshots |
| 7 | Names | New: `:Database`, `:DatabaseClose`, `:DatabaseRestore`, `Database*` highlight groups, lua module `database`, data directory `stdpath("data")/database` |
| 8 | Engine protocol | One JSON message per line over the engine's stdin / stdout |
| 9 | SQLite driver | Pure Go (no C compiler in the build) |
| 10 | Rows shown per result | 100 per page (`result.page_size`, configurable), with next / previous page |
| 11 | A run with several statements | One result per statement, paged through in the result pane; one history entry per statement |
| 12 | Redis | My call: commands one per line, key sidebar, reply grids; read-only at first, editing a later optional phase |

## What stays the same

Taken from the fork's help file and source, and kept as is:

- One tabpage per connection. `:Database` picks a connection, `:Database <name>` opens or
  focuses it, `:Database list`, `:Database query <sql>`, `:Database debug [runs]`,
  `:DatabaseClose [name]`, `:DatabaseRestore` (dbab's commands under the new name).
- Layout presets `classic` and `wide`, or a custom list of rows. This config's setup stays:
  editor | sidebar over result | history.
- Sidebar tree: `buffers` (with `new`), `saved queries`, then the schemas, tables, views and
  columns with their types and key markers. Same keys: expand, refresh, rename, new, copy name,
  `SELECT` / `INSERT` template, delete, copy / paste a saved query.
- Query editor: tabs in the winbar, saved and unsaved queries, `<CR>` runs the buffer (normal
  mode) or the selection (visual mode), keywords uppercased on leaving insert mode.
- Result pane: styles `table`, `json`, `vertical`, `markdown`, `raw`; zebra rows, sticky
  header, highlighting by data type, winbar with the query, row count and duration; yank the row
  or everything as JSON.
- History pane: compact and detailed styles, verb colors, hint badges, load or re-run.
- Editing: the same rules decide whether a result is editable (one table, no join / aggregate /
  expression, primary key present), the same confirmation float shows the generated SQL.
- Connection hooks (`pre_open`, `post_open`, `pre_close`, `post_close`), help popups (`?`), the
  debug dump, every option of `setup()`, every keymap option.

Only the names differ (decision 7): every `Dbab*` highlight group is `Database*`, the result
filetype `dbab_result` is `database_result`, the types `Dbab.*` are `Database.*`. Saved queries
and history in `stdpath("data")/dbab` are copied to the new directory the first time, if it does
not exist yet.

## What changes

| | dbab today | With the engine |
|---|---|---|
| Running a query | Blocks neovim until the client exits | In the background; `<C-c>` cancels it on the server |
| Session | A new connection per query | One connection per workbench: `BEGIN` in one run and `COMMIT` in a later one works, `SET` and temp tables persist |
| Transaction state | Unknown | A badge in the result winbar while a transaction is open |
| `NULL` | A sentinel string; on MySQL a `'NULL'` string and a real null look the same | Exact for every database |
| Type highlighting | Guessed from the text of each cell | From the column's real type |
| Large results | Everything is read and rendered | 100 rows per page (decision 10); the winbar shows the page |
| Several statements in one run | One blob of output | One result per statement, paged (decision 11) |
| Password | On the client's command line (`-p...`) | Sent over the engine's stdin, never in a process list |
| `raw` style | The CLI's own output | Tab-separated text (there is no CLI output any more) |
| Redis | No | Yes |
| Dependencies | vim-dadbod, the CLI clients; nui for an unused popup | The engine only |

New keys, all configurable like the others: cancel the running query; next / previous page of
rows; next / previous result of the run. Nothing else moves.

### Paging

Two things are paged in the result pane, each with its own pair of keys, both shown in the
winbar (`rows 101-200 of 1 240`, `result 2/4`):

- **Rows.** A result shows `result.page_size` rows (default 100). The engine keeps the rows of
  the current results and hands out a page at a time, so neovim never holds more than a page.
  The engine itself stops reading at `result.max_rows` (default 10 000) and marks the result as
  cut there.
- **Results.** A run of four statements gives four results. The pane opens on the last one;
  the keys move between them. A statement without rows (`UPDATE`, `CREATE`) is a result too:
  its page is the count of rows it changed.

Each statement also gets its own history entry, with its own duration and row count, so the four
statements of a run are four lines in the history pane (dbab logs the whole run as one).

Editing works on the page shown: a page with unsaved edits has to be written or discarded
before moving to another page or result.

## Architecture

```text
  neovim                                            engine (Go, one process)
 ┌───────────────────────────────┐   JSON lines    ┌──────────────────────────────┐
 │ lua/database/ui/* (from dbab) │    stdin  ───▶  │ sessions                     │
 │ lua/database/core/client.lua  │  ◀───  stdout   │   postgres  mysql  sqlite    │──▶ databases
 │ lua/database/core/{schema,..} │                 │   redis                      │
 └───────────────────────────────┘                 └──────────────────────────────┘
```

- The engine starts with the first workbench and exits when neovim does (its stdin closes).
- A workbench has one **session**: a dedicated connection for what the user runs, plus a second
  one for the sidebar and completion, so browsing the schema never waits behind a long query
  and never lands inside the user's transaction.
- If the engine dies or the connection drops, the workbench shows it; the next run reconnects.
  Session state (open transaction, `SET`) is lost and the winbar says so.

### Protocol

Requests `{id, method, params}`, replies `{id, result}` or `{id, error}`, and notifications
`{method, params}` from the engine for runs in progress.

| Method | Purpose |
|---|---|
| `hello` | Version and supported databases (`:checkhealth database`) |
| `open` / `close` | Create / end a session from connection settings |
| `run` | Run text on the session. Notifications: one per statement (its text, columns, first page, row count or rows affected, duration, server notices), then `done` (transaction state, error) |
| `rows` | A page of a result of the last run (`result`, `offset`, `limit`) |
| `cancel` | Cancel a run |
| `tree` | Children of a sidebar node: schemas, tables, columns; for Redis databases, key prefixes, keys |
| `completion` | Tables and columns of a session, flat, for blink |
| `describe` | Columns and primary key of a table (editability) |
| `apply` | Statements with parameters and the row count each must affect, all or nothing |

Every message is recorded, passwords masked, for `:Database debug` (it shows this traffic
instead of the CLI's).

### Values

A cell is JSON `null` (SQL `NULL`) or a string holding the value as text, rendered by the
engine: big integers and decimals keep every digit, binary data arrives as hex. Each column
carries its type name and a class (number, string, boolean, date/time, uuid, json, binary); the
grid highlights by class and the JSON yank uses it to decide what is quoted. A cell over 16 KiB
arrives cut and marked, and cannot be edited.

### Drivers

| Database | Library | Cancel | Transaction state |
|---|---|---|---|
| PostgreSQL | `jackc/pgx` | Cancel request to the server | From the protocol |
| MySQL / MariaDB | `go-mysql-org/go-mysql` client, else `go-sql-driver/mysql` | `KILL QUERY` from a second connection | Server status flags |
| SQLite | `modernc.org/sqlite` | Interrupt | Autocommit flag |
| Redis | `redis/go-redis` (RESP3) | Closes the blocked connection | `MULTI` tracking |

These are assumptions from the libraries' documentation, not yet tried: phase 0 checks each one
(table above, plus multi-statement runs and text values for every column type) before anything
is built on it.

## Redis

Redis has no tables, so three places differ; the rest of the workbench is the same.

- **Editor:** Redis commands, one per line (filetype `redis`), quoted like `redis-cli`. `<CR>`
  runs the buffer or the selection.
- **Result:** one command gives a grid by reply type: a single value, a list (index, value), a
  hash (field, value), a sorted set (member, score), a stream (id, fields). Several commands
  are several results, paged like SQL statements (decision 11).
- **Sidebar:** in place of schemas: the databases with their key counts, then keys grouped by
  `:` prefix, each with its type and time to live. Keys are listed with `SCAN`, in pages, never
  `KEYS`. Opening a key runs the read command for its type in a tab.
- **Completion:** command names and the key names already listed.
- Read-only at first (decision 12).

## Editing

The fork's rules and flow, with the write moved into the engine.

1. `core/provenance` (kept) decides from the query whether the grid is editable and the winbar
   says why when it is not.
2. Cells are edited in the buffer; a deleted line is a `DELETE`. `:w` builds the statements.
3. The confirmation float shows them as SQL, as now.
4. `apply` runs them in one transaction with the values as parameters, and requires each
   statement to change exactly one row. Otherwise everything is rolled back and nothing is
   written. (dbab does this by wrapping SQL text in a guard; the engine counts rows itself.)
5. If the user already has a transaction open, the write uses a savepoint inside it and does
   not commit.
6. The original query runs again.

Closing a workbench with an open transaction asks first (it would be rolled back).

## Connections

`db.connection(type, conn)` in a `.nvim.lua`, recorded by the workspace tracker and removed on
reload, with completion of the fields for the type given.

| Type | Fields |
|---|---|
| `postgres` / `postgresql` | `name`, `username`, `password`, `host`, `port`, `db`, `ssl`, `hooks` |
| `mysql` / `mariadb` | the same |
| `sqlite` | `name`, `path` (relative to the workspace root), `hooks` |
| `redis` | `name`, `host`, `port`, `username`, `password`, `db` (number), `tls`, `hooks` |
| any | `name`, `url`, `hooks` instead of the fields |

The old field names (`username`, `db`) stay. Connections are passed to the engine as fields, not
as a URL, so a password with `@` or `/` in it needs no escaping.

## Frontend: what happens to each file of the fork

About 10 500 lines of Lua in the fork. Kept: copied as is apart from the rename
(`require("dbab...")` becomes `require("database...")`, `Dbab` becomes `Database`).

| Files | Lines | Fate |
|---|---|---|
| `ui/workbench`, `tabs`, `history`, `sticky`, `keywords`, `confirm`, `help`, `highlights`, `icons` | 3 400 | Kept |
| `core/storage`, `history`, `hooks`, `provenance`, `dialect`, `config`, `types`, `debug`; `init`, `utils/selection` | 1 900 | Kept (`dialect` only renders SQL for the confirmation float now; `config` gains `result.page_size`, `result.max_rows` and the paging keys) |
| `ui/sidebar` | 930 | Adapted: nodes come from `tree`, loaded in the background |
| `ui/result`, `winbar`, `query`, `keymaps` | 1 300 | Adapted: structured results, runs in the background, cancel, transaction badge, paging |
| `ui/editable` | 410 | Adapted: writes through `apply` |
| `core/schema`, `cache`, `connection`, `trace`; `blink_dbab` (now `blink_database`) | 1 100 | Adapted to the engine |
| `core/executor`, `core/adapter`, most of `utils/parser` | 1 000 | Replaced by `core/client.lua` (engine process, requests, notifications) |
| `ui/grid` (nui popup, unused), `cmp_dbab` (nvim-cmp) | 420 | Dropped |

Two things in this config change with it:

- **heirline:** the editor buffers are `acwrite`, so heirline would draw its breadcrumb over the
  workbench's tab bar. The winbar is left to the workbench in its windows.
- **Leftovers of the dbab plugin setup:** the `dbab` and `dadbod` pins and the blink hook go;
  the workspace self-test entry and `db.connection` stay under the same names, so
  `test/.nvim.lua` keeps working.

## Module layout

```text
modules/plugins/database/
  PLAN.md
  default.nix          builds the engine (buildGoModule, CGO off), makes ./lua a local plugin,
                       passes the engine's path to lua (nixInfo), workspace tracker, types
  init.lua             lze spec (:Database*), setup() with this config's options, <leader>bb
  _workspace.lua       db.connection(...)
  _meta.lua            types of db.connection for .nvim.lua
  lua/database/        the frontend; lua/database/health.lua is :checkhealth database
  lua/blink_database/  completion source
  engine/              go.mod, main.go (binary `database-engine`),
                       internal/{rpc,session,value,driver/{postgres,mysql,sqlite,redis}}
  tests/               lua specs (plenary, headless)
```

`go` is added to the devshell for `go test` and `go mod tidy`. The engine's dependencies are
fetched by nix behind a fixed hash (`vendorHash`), updated when `go.mod` changes.

Build cost: the engine is a Go build, with the SQLite driver the largest part. I expect minutes
for the first build and nothing after that until the engine's source changes; not measured.
I will say so before starting any build that could take longer.

## Tests

| What | How |
|---|---|
| Engine units (protocol, value text, Redis command parsing) | `go test`, also run by the nix build |
| Engine against real databases | `go test` with a tag, against `test/compose.yaml` (MariaDB, PostgreSQL; Redis added), SQLite in a temp file |
| Lua modules | The fork's plenary specs for every kept or adapted module, run headless in `nvim_dev` |
| Editing end to end | The fork's integration specs, pointed at the engine |
| `db.connection` | Already in `:checkhealth workspace` |
| Recipes | `just test-db` (units), `just test-db-integration` (starts the compose services) |

The look of the workbench (layout, colors, winbars) cannot be checked headless: each phase ends
with a short list of things to look at in `nvim_dev`.

## Phases

Each phase ends with something usable.

0. **Spike.** Engine skeleton (`hello`, `open`, `run`) for PostgreSQL and SQLite, built by nix;
   a Lua client that runs a `SELECT` from headless neovim. Checks the driver assumptions.
1. **Workbench on the engine**, PostgreSQL, MySQL / MariaDB, SQLite. The frontend is ported;
   run, cancel, result styles, paging (rows and results), one history entry per statement,
   sidebar, tabs, saved queries, history, hooks, debug dump, completion, workspace connections.
   Old pins removed. Ends at what dbab can do today for reading.
2. **Editing.** The editable grid through `apply` (per page), the transaction badge, savepoints,
   cut cells.
3. **Redis.** Driver, command editor, key sidebar, reply grids, completion.
4. **Finish.** `:checkhealth database`, a statusline component (connection, running,
   transaction), README, `AGENTS.md` and `TODO.md`. Optional: Redis editing.

## Risks

- **Size of the port.** About 9 000 lines: 5 300 copied unchanged, 3 800 adapted. Done file by
  file, each with its spec, so a regression shows up in the file that caused it.
- **Driver assumptions** (cancel on MySQL, transaction state, multi-statement runs on SQLite):
  checked in phase 0; the fallback for each is to drop that one nicety for that database.
- **Matching "exactly".** Rendering code is copied, so the look should carry over, but it is
  only confirmed by looking at it.
- **Engine crash or dropped connection** loses session state. Shown, never hidden.

## Out of scope

- Running a `.sql` file outside a workbench.
- Connections declared in nix or saved from the UI (the workspace file is the only source).
- Other databases, SSH tunnels built in (the hooks cover tunnels, as now).
- Export to files, charts, ER diagrams.
