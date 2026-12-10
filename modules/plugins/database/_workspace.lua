-- Workspace tracker (plugins/core/workspace): the `db` global of a workspace file, the old
-- config's `ctx:db(...)`:
--   db.connection("mysql", { name = "local", username = "root", password = "root", db = "app" })
--   db.connection("postgres", { { name = "a", ... }, { name = "b", ... } })   -- a list works too
--   db.connection("sqlite", { name = "file", path = "app.db" })               -- from the workspace root
--   db.connection("url", { name = "prod", url = vim.env.DATABASE_URL })
-- Each connection is added to the workbench's list (./init.lua) and removed when the workspace
-- file is unloaded. The fields go to the engine as they are (`params`), never through a URL, so
-- a password needs no escaping; `url` is only the label the workbench knows the connection by.
-- Types: ./_meta.lua.
---@param ws WorkspaceTracker
return function(ws)
	local registry = require("workspace-db")

	-- type given -> the engine's type, which is also the scheme of the label
	local databases = {
		postgres = "postgres",
		postgresql = "postgres",
		mysql = "mysql",
		mariadb = "mysql",
		sqlite = "sqlite",
		url = "url",
	}

	---@param real string a database URL
	---@return string|nil the engine's type
	local function type_of_url(real)
		local scheme = real:match("^(%a[%w+.-]*):")
		scheme = scheme and scheme:lower() or ""
		if scheme:match("^postgres") then
			return "postgres"
		elseif scheme == "mysql" or scheme == "mariadb" then
			return "mysql"
		elseif scheme:match("^sqlite") or scheme == "file" then
			return "sqlite"
		end
	end

	---@param kind string the engine's type, or "url"
	---@param conn table
	---@param root string workspace root
	---@return table connection of the workbench
	local function to_connection(kind, conn, root)
		vim.validate("conn.name", conn.name, "string")
		local params
		if kind == "url" then
			vim.validate("conn.url", conn.url, "string")
			kind = type_of_url(conn.url)
			if not kind then
				error(("db.connection: %q: no database type in its url"):format(conn.name), 3)
			end
			params = { type = kind, url = conn.url }
		elseif kind == "sqlite" then
			vim.validate("conn.path", conn.path, "string")
			local path = conn.path
			if path ~= ":memory:" and not vim.startswith(path, "/") then
				path = vim.fs.normalize(vim.fs.joinpath(root, path))
			end
			params = { type = kind, path = path }
		else
			local ssl = conn.ssl
			if ssl ~= nil then
				ssl = ssl == true or ssl == 1
			end
			params = {
				type = kind,
				host = conn.host,
				port = conn.port,
				username = conn.username,
				password = conn.password,
				db = conn.db,
				ssl = ssl,
				options = conn.options,
			}
		end
		return {
			name = conn.name,
			-- a label, not an address: unique per connection, its scheme the database type
			url = ("%s://%s"):format(kind, conn.name),
			params = params,
			hooks = conn.hooks,
		}
	end

	---@param kind string
	---@param conns table|table[]
	local function connection(kind, conns)
		vim.validate("type", kind, "string")
		vim.validate("conn", conns, "table")
		local engine_type = databases[kind]
		if not engine_type then
			error(("db.connection: unknown database type %q (postgres, mysql, mariadb, sqlite, url)"):format(kind), 2)
		end
		if not vim.islist(conns) then
			conns = { conns }
		end
		local root = workspace.root or vim.fn.getcwd()
		local added = {}
		for _, conn in ipairs(conns) do
			local entry = to_connection(engine_type, conn, root)
			registry.entries[#registry.entries + 1] = entry
			added[entry] = true
		end
		registry.sync()
		ws.record(function()
			registry.entries = vim.tbl_filter(function(entry)
				return not added[entry]
			end, registry.entries)
			registry.sync()
		end)
	end

	ws.global("db", { connection = connection })
end
