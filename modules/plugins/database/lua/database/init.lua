local M = {}

M.config = require("database.config")
M.core = require("database.core")
M.ui = require("database.ui")

---@param opts? Database.Config
function M.setup(opts)
	M.config.setup(opts)
	M.ui.highlights.setup()

	M.core.storage.migrate()
end

--- Open a workbench, asking which connection when not told.
---
--- Each connection gets its own tabpage; naming one that is already open
--- focuses that tabpage rather than building a second.
---@param name? string connection name
function M.open(name)
	if name ~= nil then
		M.ui.workbench.open_for(name)
		return
	end

	local names = vim.tbl_map(function(conn)
		return conn.name
	end, M.core.connection.list_connections())
	table.sort(names)

	if #names == 0 then
		vim.notify("[database] No connections configured", vim.log.levels.WARN)
		return
	end

	-- The only connection needs no choosing: asking the user to confirm their
	-- one option is ceremony, and one database is the common case.
	if #names == 1 then
		M.ui.workbench.open_for(names[1])
		return
	end

	-- `vim.ui.select` is asynchronous and cancellable, so everything past the
	-- choice happens in the callback. It opens by *name*, so it stays correct
	-- even if the user moves tabs while the prompt is up.
	vim.ui.select(names, { prompt = "database: open connection" }, function(choice)
		if choice == nil then
			return
		end

		M.ui.workbench.open_for(choice)
	end)
end

--- Run a query in the current workbench, as if typed in its editor.
---@param query string
function M.execute(query)
	local wb = M.ui.workbench.current()
	if not wb then
		vim.notify("[database] Not in a database workbench. Open one with :Database first.", vim.log.levels.WARN)
		return
	end

	M.ui.workbench.execute_query({ query = query })
end

--- Deprecated: connections are now opened, not switched to.
---@param name string
function M.connect(name)
	vim.notify("[database] `connect` is deprecated, use `:Database " .. tostring(name) .. "`", vim.log.levels.WARN)
	M.open(name)
end

--- Deprecated alias for `open()`.
function M.pick_connection()
	vim.notify("[database] `pick_connection` is deprecated, use `:Database`", vim.log.levels.WARN)
	M.open()
end

--- List available connections
function M.list_connections()
	local connections = M.core.connection.list_connections()
	if #connections == 0 then
		vim.notify("[database] No connections configured", vim.log.levels.WARN)
		return
	end

	local lines = { "Available connections:" }
	for i, conn in ipairs(connections) do
		local open = M.ui.workbench.get(conn.name) and " (open)" or ""
		table.insert(lines, string.format("  %d. %s%s", i, conn.name, open))
	end
	vim.notify(table.concat(lines, "\n"), vim.log.levels.INFO)
end

--- Close a workbench
---@param name? string connection name; defaults to the current workbench
function M.close(name)
	M.ui.workbench.close(name)
end

--- Restore the workbench layout
function M.restore()
	M.ui.workbench.restore()
end

--- Open the traffic dump: every query database sent and everything the sql
--- client answered with, in one buffer. Recording is always on, so a failure
--- can be read after it happened; `config.debug.history` is how far back it
--- goes. See `database.debug`.
---@param opts? { runs?: integer }
---@return integer buf
function M.debug(opts)
	return require("database.debug").open(opts)
end

return M
