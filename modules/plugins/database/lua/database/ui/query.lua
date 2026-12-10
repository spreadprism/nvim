local executor = require("database.core.executor")
local connection = require("database.core.connection")
local storage = require("database.core.storage")
local query_history = require("database.core.history")
local selection = require("database.utils.selection")

local function get_history_ui()
	return require("database.ui.history")
end

local M = {}

local workbench

function M.setup(workbench_ref)
	workbench = workbench_ref
end

-- Proxied onto the workbench instance (see ui/workbench.lua).
local QUERY_FIELDS = { history = true, history_index = true }

setmetatable(M, {
	__index = function(_, k)
		if QUERY_FIELDS[k] then
			return workbench._state().query[k]
		end
	end,
	__newindex = function(t, k, v)
		if QUERY_FIELDS[k] then
			workbench._state().query[k] = v
			return
		end
		rawset(t, k, v)
	end,
})

---@param buf number
---@param callback? fun(success: boolean)
function M.save_query_by_buf(buf, callback)
	local tab = nil
	for _, t in ipairs(workbench.query_tabs) do
		if t.buf == buf then
			tab = t
			break
		end
	end
	if not tab then
		if callback then
			callback(false)
		end
		return
	end

	local conn_name = tab.conn_name or workbench.get_active_connection_context()
	if not conn_name then
		vim.notify("[database] No connection for query", vim.log.levels.WARN)
		if callback then
			callback(false)
		end
		return
	end

	local lines = vim.api.nvim_buf_get_lines(tab.buf, 0, -1, false)
	local content = table.concat(lines, "\n")

	local function do_save(name)
		local ok, err = storage.save_query(conn_name, name, content)
		if ok then
			tab.name = name
			tab.modified = false
			tab.is_saved = true
			workbench.refresh_tabbar()
			require("database.ui.sidebar").refresh()
			vim.notify("[database] Saved: " .. name, vim.log.levels.INFO)
			if callback then
				callback(true)
			end
		else
			vim.notify("[database] Save failed: " .. (err or "unknown"), vim.log.levels.ERROR)
			if callback then
				callback(false)
			end
		end
	end

	if tab.is_saved then
		do_save(tab.name)
	else
		vim.schedule(function()
			vim.ui.input({
				prompt = "Query name: ",
				default = tab.name:match("^query%-") and "" or tab.name,
			}, function(input)
				if input and input ~= "" then
					if storage.query_exists(conn_name, input) then
						vim.ui.select({ "Overwrite", "Cancel" }, {
							prompt = "Query '" .. input .. "' already exists",
						}, function(choice)
							if choice == "Overwrite" then
								do_save(input)
							else
								if callback then
									callback(false)
								end
							end
						end)
					else
						do_save(input)
					end
				else
					if callback then
						callback(false)
					end
				end
			end)
		end)
	end
end

---@param callback? fun(success: boolean)
function M.save_current_query(callback)
	local tab = workbench.get_active_tab()
	if not tab then
		vim.notify("[database] No active query tab", vim.log.levels.WARN)
		if callback then
			callback(false)
		end
		return
	end
	M.save_query_by_buf(tab.buf, callback)
end

---@param query_name string
---@param content string
---@param conn_name string
function M.open_saved_query(query_name, content, conn_name)
	if not workbench.tab_nr or not vim.api.nvim_tabpage_is_valid(workbench.tab_nr) then
		workbench.open()
	end

	for i, tab in ipairs(workbench.query_tabs) do
		if tab.name == query_name and tab.conn_name == conn_name and tab.is_saved then
			workbench.switch_tab(i)
			if workbench.editor_win and vim.api.nvim_win_is_valid(workbench.editor_win) then
				vim.api.nvim_set_current_win(workbench.editor_win)
			end
			return
		end
	end

	-- in place of a lone empty scratch tab
	workbench.open_tab(query_name, content, conn_name, true)

	if workbench.editor_win and vim.api.nvim_win_is_valid(workbench.editor_win) then
		vim.api.nvim_set_current_win(workbench.editor_win)
	end
end

---@class Database.ExecuteOpts
---@field query string|nil Explicit query text to run instead of the buffer contents
---@field visual boolean|nil Run only the current visual selection

---@param opts Database.ExecuteOpts|nil
function M.execute_query(opts)
	opts = opts or {}

	if not workbench.editor_buf or not vim.api.nvim_buf_is_valid(workbench.editor_buf) then
		return
	end

	local query
	if opts.query then
		query = opts.query
	elseif opts.visual then
		query = selection.get_visual(workbench.editor_buf)
	else
		local lines = vim.api.nvim_buf_get_lines(workbench.editor_buf, 0, -1, false)
		query = table.concat(lines, "\n")
	end
	query = vim.trim(query or "")

	if query == "" then
		vim.notify(opts.visual and "[database] Empty selection" or "[database] Empty query", vim.log.levels.WARN)
		return
	end

	-- The tab's own connection, not the session-global one: otherwise a tab
	-- pinned to one database completes against it but executes against another.
	local conn_name, url = workbench.get_active_connection_context()
	if not url then
		vim.notify("[database] No active connection", vim.log.levels.WARN)
		return
	end

	-- One statement at a time per connection: a second would only queue behind
	-- the first on the same session.
	if executor.is_running(url) then
		vim.notify("[database] A query is still running on this connection (cancel it first)", vim.log.levels.WARN)
		return
	end

	table.insert(M.history, 1, query)
	if #M.history > 100 then
		table.remove(M.history)
	end
	M.history_index = 0

	-- The answer arrives later, possibly while another tabpage is on screen:
	-- everything below renders into the workbench the query was started from.
	local wb = workbench._state()
	local result_mod = require("database.ui.result")
	local run = result_mod.begin_run(url, conn_name, query)

	executor.run(url, query, {
		on_result = function(result)
			workbench.with(wb, function()
				if wb.closed then
					return
				end

				-- One history entry per statement, with its own timing: a script
				-- of four statements is four things that happened.
				if not opts.silent then
					query_history.add({
						query = result.statement or query,
						timestamp = os.time(),
						conn_name = conn_name or "unknown",
						duration_ms = result.elapsed_ms,
						row_count = result.has_rows and (result.total or 0) or math.max(result.affected or 0, 0),
					})
					if wb.history_win and vim.api.nvim_win_is_valid(wb.history_win) then
						get_history_ui().render()
					end
				end

				result_mod.add_result(run, result)
			end)
		end,
		on_done = function(done, err)
			workbench.with(wb, function()
				if wb.closed then
					return
				end
				result_mod.finish_run(run, done, err)
			end)
		end,
	})
end

--- Ask the server to stop the query running on the active connection.
function M.cancel_query()
	local _, url = workbench.get_active_connection_context()
	if not url or not executor.is_running(url) then
		vim.notify("[database] No query is running", vim.log.levels.INFO)
		return
	end
	executor.cancel(url, function(stopped)
		if stopped then
			vim.notify("[database] Cancel sent", vim.log.levels.INFO)
		end
	end)
end

---@return number|nil
local function delete_existing_buf(name)
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_valid(buf) then
			local buf_name = vim.api.nvim_buf_get_name(buf)
			if buf_name:match(vim.pesc(name)) then
				pcall(vim.api.nvim_buf_delete, buf, { force = true })
			end
		end
	end
end

M.delete_existing_buf = delete_existing_buf

return M
