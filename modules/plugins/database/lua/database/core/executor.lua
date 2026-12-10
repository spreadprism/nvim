local client = require("database.core.client")
local connection = require("database.core.connection")
local config = require("database.config")
local trace = require("database.core.trace")

--- Running things on a connection, through the engine.
---
--- A connection has two channels. What the user runs goes through `run`: one
--- at a time, in the background, on the connection that holds their
--- transaction. What the UI itself needs to know (the schema tree, a table's
--- key) goes through `query`, on a second connection, so it neither waits
--- behind a long statement nor lands inside the user's transaction.
---@class Database.Executor
local M = {}

---@class Database.Executor.Session
---@field id string|nil engine session id, once open
---@field waiting fun(id: string|nil, err: string|nil)[]|nil callbacks of an open in progress
---@field tx string|nil last transaction state the engine reported
---@field running boolean a `run` is in progress

---@type table<string, Database.Executor.Session> by resolved url
local sessions = {}

client.on_exit(function()
	sessions = {}
end)

---@param url string
---@return string|nil
local function conn_name(url)
	local conn = connection.get_connection_by_url(url)
	return conn and conn.name or nil
end

---@param url string
---@return Database.Executor.Session
local function entry(url)
	sessions[url] = sessions[url] or { running = false }
	return sessions[url]
end

--- The engine session of a connection, opening it on first use.
---@param url string
---@param callback fun(id: string|nil, err: string|nil)
local function with_session(url, callback)
	local session = entry(url)
	if session.id then
		return callback(session.id, nil)
	end
	if session.waiting then
		session.waiting[#session.waiting + 1] = callback
		return
	end

	session.waiting = { callback }
	local run = trace.next_run()
	trace.record(run, "spawn", "open " .. tostring(connection.parse_type(url)), conn_name(url))
	client.request("open", connection.params(url), function(result, err)
		local waiting = session.waiting or {}
		session.waiting = nil
		if err or type(result) ~= "table" then
			sessions[url] = nil
			trace.record(run, "stderr", tostring(err or "no session"))
			for _, fn in ipairs(waiting) do
				fn(nil, tostring(err or "the engine opened no session"))
			end
			return
		end
		session.id = result.session
		session.tx = result.tx
		trace.record(run, "exit", "connected")
		for _, fn in ipairs(waiting) do
			fn(session.id, nil)
		end
	end)
end

--- Send a request on a session. A session the engine no longer knows (it was
--- restarted) is reopened once.
---@param url string
---@param method string
---@param params table without `session`
---@param callback fun(result: any, err: string|nil)
---@param retried? boolean
local function request(url, method, params, callback, retried)
	with_session(url, function(id, err)
		if not id then
			return callback(nil, err)
		end
		params.session = id
		client.request(method, params, function(result, request_err)
			if request_err and not retried and tostring(request_err):match("^no session") then
				sessions[url] = nil
				return request(url, method, params, callback, true)
			end
			callback(result, request_err)
		end)
	end)
end

---@param result table one result of the engine
---@return string
local function describe(result)
	if result.error and result.error ~= "" then
		return result.error
	end
	if result.has_rows then
		return ("%d row%s%s"):format(
			result.total or 0,
			result.total == 1 and "" or "s",
			result.truncated and " (cut)" or ""
		)
	end
	if (result.affected or -1) >= 0 then
		return ("%d row%s affected"):format(result.affected, result.affected == 1 and "" or "s")
	end
	return "ok"
end

local next_token = 0

---@class Database.RunHandlers
---@field on_result fun(result: table) once per statement, in order, as each finishes
---@field on_done fun(done: table|nil, err: string|nil) once, after the last result

--- Run text on a connection, in the background.
---@param url string
---@param text string
---@param handlers Database.RunHandlers
function M.run(url, text, handlers)
	local cfg = config.get().result
	local session = entry(url)
	local run = trace.next_run()
	local name = conn_name(url)
	local started = vim.uv.now()

	next_token = next_token + 1
	local token = ("r%d"):format(next_token)

	trace.record(run, "spawn", "run", name)
	trace.record(run, "sent", text, name)

	session.running = true
	client.listen(token, function(result)
		trace.record(run, result.error and result.error ~= "" and "stderr" or "received", describe(result))
		handlers.on_result(result)
	end)

	request(url, "run", {
		token = token,
		text = text,
		page_size = cfg.page_size,
		max_rows = cfg.max_rows,
		max_cell = cfg.max_cell,
	}, function(done, err)
		client.listen(token, nil)
		-- the session may have been dropped (engine gone) while this ran
		local current = sessions[url]
		if current then
			current.running = false
			if type(done) == "table" then
				current.tx = done.tx
			end
		end
		if err then
			trace.record(run, "error", tostring(err))
		end
		trace.record(run, "exit", ("%s in %dms"):format(err and "failed" or "done", vim.uv.now() - started))
		handlers.on_done(type(done) == "table" and done or nil, err)
	end)
end

--- Rows of a result of the last run, beyond the first page.
---@param url string
---@param index integer 0-based result of the run
---@param offset integer 0-based first row
---@param limit integer
---@param callback fun(page: { rows: any[][], offset: integer, cut: integer[][] }|nil, err: string|nil)
function M.rows(url, index, offset, limit, callback)
	request(url, "rows", { result = index, offset = offset, limit = limit }, callback)
end

--- Ask the server to stop what is running on a connection.
---@param url string
---@param callback? fun(stopped: boolean)
function M.cancel(url, callback)
	local session = sessions[url]
	if not session or not session.id then
		if callback then
			callback(false)
		end
		return
	end
	client.request("cancel", { session = session.id }, function(result)
		if callback then
			callback(result == true)
		end
	end)
end

---@param url string
---@return boolean
function M.is_running(url)
	local session = sessions[url]
	return session ~= nil and session.running
end

--- The transaction state last reported for a connection:
--- "idle", "active", "failed" or "unknown".
---@param url string
---@return string
function M.tx(url)
	local session = sessions[url]
	return session and session.tx or "idle"
end

--- Results of a query the UI itself asks, whole, on the connection's second
--- channel. `err` is set when the engine could not run it or when a statement
--- failed.
---@param url string
---@param text string
---@param callback fun(results: table[]|nil, err: string|nil)
function M.query_async(url, text, callback)
	local run = trace.next_run()
	local name = conn_name(url)
	local started = vim.uv.now()
	trace.record(run, "spawn", "query", name)
	trace.record(run, "sent", text, name)

	request(url, "query", { text = text }, function(answer, err)
		local results = type(answer) == "table" and answer.results or nil
		if not err and type(results) == "table" then
			for _, result in ipairs(results) do
				if result.error and result.error ~= "" then
					err = result.error
				end
			end
		end
		if err then
			trace.record(run, "stderr", tostring(err))
		elseif results and results[#results] then
			trace.record(run, "received", describe(results[#results]))
		end
		trace.record(run, "exit", ("%s in %dms"):format(err and "failed" or "done", vim.uv.now() - started))
		callback(not err and results or nil, err)
	end)
end

--- `query_async`, waited for. Only for what a redraw cannot do without.
---@param url string
---@param text string
---@return table[]|nil results
---@return string|nil err
function M.query(url, text)
	local done, results, err = false, nil, nil
	M.query_async(url, text, function(r, e)
		done, results, err = true, r, e
	end)

	local finished = vim.wait(config.get().query_timeout, function()
		return done
	end, 5)
	if not finished then
		return nil, "the database did not answer in time"
	end
	return results, err
end

---@class Database.Statement
---@field sql string with the dialect's placeholders
---@field params any[] text values; `vim.NIL` is NULL
---@field expect integer rows the statement must change, -1 for any

--- Write statements as one unit: all of them, each changing the rows it
--- expects, or nothing.
---@param url string
---@param statements Database.Statement[]
---@param callback fun(ok: boolean, err: string|nil)
function M.apply(url, statements, callback)
	local run = trace.next_run()
	local name = conn_name(url)
	local started = vim.uv.now()
	trace.record(run, "spawn", "apply", name)
	for _, statement in ipairs(statements) do
		trace.record(run, "sent", statement.sql .. "  -- " .. vim.json.encode(statement.params), name)
	end

	request(url, "apply", { statements = statements }, function(result, err)
		local session = sessions[url]
		if session and type(result) == "table" then
			session.tx = result.tx
		end
		if err then
			trace.record(run, "stderr", tostring(err))
		end
		trace.record(run, "exit", ("%s in %dms"):format(err and "failed" or "done", vim.uv.now() - started))
		callback(err == nil, err)
	end)
end

--- Close a connection's session: its transaction, if any, is rolled back.
---@param url string
function M.close(url)
	local session = sessions[url]
	sessions[url] = nil
	if session and session.id and client.running() then
		client.request("close", { session = session.id }, function() end)
	end
end

return M
