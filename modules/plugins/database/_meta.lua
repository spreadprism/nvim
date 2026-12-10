---@meta
---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field
-- (this file is also loaded as its own store copy, a lazydev library: every definition twice)
-- The `db` global of a workspace file (`.nvim.lua`): connections of the database workbench
-- (./_workspace.lua). A LuaLS library for `.nvim.lua` buffers (lazydev), never run.

---@class workspace.db.Connection
---@field name string shown in the workbench's connection list; `:Database <name>` opens it
---@field hooks? Database.HooksConfig lifecycle hooks of this connection only (a tunnel, a proxy)

---@class workspace.db.Server: workspace.db.Connection
---@field username string
---@field password? string
---@field host? string default "127.0.0.1"; a path starting with `/` is a unix socket (mysql)
---@field port? integer default 5432 (postgres), 3306 (mysql / mariadb)
---@field db? string database; empty: the server's default
---@field ssl? 0|1|boolean require / disable TLS; unset: the driver's default

---@class workspace.db.Postgres: workspace.db.Server
---@field options? table<string, string> extra libpq settings, e.g. `{ sslmode = "verify-full" }`

---@class workspace.db.Mysql: workspace.db.Server

---@class workspace.db.Sqlite: workspace.db.Connection
---@field path string database file, relative to the workspace root; ":memory:" for a private one

--- A whole URL instead of the fields, e.g. `vim.env.DATABASE_URL`.
---@class workspace.db.Url: workspace.db.Connection
---@field url string `postgres://user:pass@host:5432/db`, `mysql://...`, `sqlite:app.db`

---@class workspace.Db
db = {}

--- A connection of the workbench (or a list of them), removed when the workspace file is
--- unloaded.
---@overload fun(type: "postgres"|"postgresql", conn: workspace.db.Postgres|workspace.db.Postgres[])
---@overload fun(type: "mysql"|"mariadb", conn: workspace.db.Mysql|workspace.db.Mysql[])
---@overload fun(type: "sqlite", conn: workspace.db.Sqlite|workspace.db.Sqlite[])
---@overload fun(type: "url", conn: workspace.db.Url|workspace.db.Url[])
---@param type "postgres"|"postgresql"|"mysql"|"mariadb"|"sqlite"|"url"
---@param conn workspace.db.Connection|workspace.db.Connection[]
function db.connection(type, conn) end
