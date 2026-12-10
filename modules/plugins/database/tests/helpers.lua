-- Shared by the specs. They run inside the real config (scripts/db/test), so the plugin is
-- already set up with the engine nix built: `setup` keeps that and replaces the rest.
local M = {}

--- The engine binary the config was built with.
---@return string
function M.engine()
	return nixInfo(nil, "info", "database", "engine") or "database-engine"
end

---@param opts? table
function M.setup(opts)
	require("database").setup(vim.tbl_deep_extend("force", { engine = M.engine() }, opts or {}))
end

--- A SQLite connection on a fresh database file.
---@param name string
---@return table connection
function M.sqlite(name)
	return { name = name, url = "sqlite://" .. name, params = { type = "sqlite", path = vim.fn.tempname() .. ".db" } }
end

---@return table|nil connection nil when the server of test/compose.yaml is not asked for
function M.postgres(name)
	if not os.getenv("DATABASE_TEST_POSTGRES") then
		return nil
	end
	return {
		name = name,
		url = "postgres://" .. name,
		params = { type = "postgres", host = "127.0.0.1", port = 5432, username = "postgres", password = "postgres" },
	}
end

---@return table|nil
function M.mysql(name)
	if not os.getenv("DATABASE_TEST_MYSQL") then
		return nil
	end
	return {
		name = name,
		url = "mysql://" .. name,
		params = { type = "mysql", host = "127.0.0.1", port = 3306, username = "root", password = "root", db = "testdb" },
	}
end

--- Wait until `done()` is true, failing the spec when it never is.
---@param done fun(): boolean
---@param what? string
function M.wait(done, what)
	local ok = vim.wait(10000, done, 5)
	assert(ok, "timed out waiting for " .. (what or "a condition"))
end

--- Run text in the current workbench and wait for the run to finish.
---@param text string
---@return table run the pane's run (see ui/result.lua)
function M.run(text)
	local workbench = require("database.ui.workbench")
	local result = require("database.ui.result")
	workbench.execute_query({ query = text })
	local run = result.run
	M.wait(function()
		return run ~= nil and not run.running
	end, "the query to finish")
	return run
end

--- Lines of the result pane of the current workbench.
---@return string[]
function M.result_lines()
	local workbench = require("database.ui.workbench")
	return vim.api.nvim_buf_get_lines(workbench.result_buf, 0, -1, false)
end

--- Close every workbench and extra tabpage.
function M.close_all()
	local workbench = require("database.ui.workbench")
	for name, wb in pairs(vim.deepcopy(workbench.registry())) do
		wb.closing_confirmed = true
		local live = workbench.get(name)
		if live then
			live.closing_confirmed = true
		end
		workbench.close(name)
	end
	while #vim.api.nvim_list_tabpages() > 1 do
		vim.cmd("tabclose")
	end
	require("database.core.schema").clear_cache()
end

return M
