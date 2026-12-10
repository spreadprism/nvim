--- The engine process and the protocol spoken with it.
---
--- One `database-engine` per neovim, started on first use and gone with the
--- editor (it exits when its stdin closes). Messages are one JSON object per
--- line: requests carry an id and get exactly one reply; the engine also sends
--- notifications (`result`) while a run is in progress.
---
--- This module knows nothing about SQL or about workbenches: `core/executor`
--- is the layer that does.
---@class Database.Client
local M = {}

--- The protocol version this frontend speaks (`session.Version` in the engine).
M.VERSION = 1

---@class Database.Client.State
---@field proc vim.SystemObj|nil
---@field next_id integer
---@field pending table<integer, fun(result: any, err: string|nil)>
---@field partial string an incomplete line, waiting for its end
---@field tokens table<string, fun(params: table)> `result` notifications, by run token
---@field stderr string[] the last lines the engine wrote to stderr
local state = { proc = nil, next_id = 0, pending = {}, partial = "", tokens = {}, stderr = {} }

--- Called when the engine goes away, so sessions can be forgotten.
---@type fun()[]
local on_exit = {}

---@param fn fun()
function M.on_exit(fn)
	on_exit[#on_exit + 1] = fn
end

---@return string
function M.engine_path()
	return require("database.config").get().engine or "database-engine"
end

---@return boolean
function M.running()
	return state.proc ~= nil
end

---@param message table
local function dispatch(message)
	if message.id ~= nil and message.id ~= vim.NIL then
		local callback = state.pending[message.id]
		state.pending[message.id] = nil
		if callback then
			local err = message.error
			if err == vim.NIL then
				err = nil
			end
			callback(message.result, err)
		end
		return
	end

	if message.method == "result" and type(message.params) == "table" then
		local handler = state.tokens[tostring(message.params.token)]
		if handler then
			handler(message.params)
		end
	elseif message.method == "log" then
		vim.notify("[database] engine: " .. tostring(message.params), vim.log.levels.WARN)
	end
end

---@param data string
local function feed(data)
	local text = state.partial .. data
	local from = 1
	while true do
		local to = text:find("\n", from, true)
		if not to then
			break
		end
		local line = text:sub(from, to - 1)
		from = to + 1
		if line ~= "" then
			local ok, message = pcall(vim.json.decode, line)
			if ok and type(message) == "table" then
				local handled, err = pcall(dispatch, message)
				if not handled then
					vim.notify("[database] " .. tostring(err), vim.log.levels.ERROR)
				end
			end
		end
	end
	state.partial = text:sub(from)
end

---@param code integer
local function exited(code)
	state.proc = nil
	state.partial = ""
	state.tokens = {}
	local pending = state.pending
	state.pending = {}
	local reason = ("the engine exited (status %d)"):format(code)
	if #state.stderr > 0 then
		reason = reason .. ": " .. state.stderr[#state.stderr]
	end
	for _, callback in pairs(pending) do
		pcall(callback, nil, reason)
	end
	for _, fn in ipairs(on_exit) do
		pcall(fn)
	end
end

--- Start the engine if it is not running.
---@return boolean ok
---@return string|nil err
function M.start()
	if state.proc then
		return true, nil
	end

	local path = M.engine_path()
	if vim.fn.executable(path) ~= 1 then
		return false, ("engine not found: %s"):format(path)
	end

	state.stderr = {}
	local ok, proc = pcall(vim.system, { path }, {
		stdin = true,
		text = false,
		stdout = function(_, data)
			if data then
				vim.schedule(function()
					feed(data)
				end)
			end
		end,
		stderr = function(_, data)
			if data then
				vim.schedule(function()
					for _, line in ipairs(vim.split(data, "\n", { trimempty = true })) do
						state.stderr[#state.stderr + 1] = line
					end
					state.stderr = vim.list_slice(state.stderr, math.max(#state.stderr - 20, 1))
				end)
			end
		end,
	}, function(out)
		vim.schedule(function()
			exited(out.code)
		end)
	end)

	if not ok then
		return false, ("could not start the engine: %s"):format(tostring(proc))
	end

	state.proc = proc
	return true, nil
end

--- Stop the engine: every connection it holds is closed.
function M.stop()
	if state.proc then
		pcall(state.proc.write, state.proc, nil)
	end
end

--- Send a request. `callback` gets the reply, exactly once.
---@param method string
---@param params table|nil
---@param callback fun(result: any, err: string|nil)
function M.request(method, params, callback)
	local ok, err = M.start()
	if not ok then
		vim.schedule(function()
			callback(nil, err)
		end)
		return
	end

	state.next_id = state.next_id + 1
	local id = state.next_id
	state.pending[id] = callback

	local line = vim.json.encode({ id = id, method = method, params = params or vim.empty_dict() }) .. "\n"
	local written, write_err = pcall(state.proc.write, state.proc, line)
	if not written then
		state.pending[id] = nil
		vim.schedule(function()
			callback(nil, ("could not reach the engine: %s"):format(tostring(write_err)))
		end)
	end
end

--- Send a request and wait for its reply, keeping the event loop turning.
---
--- For the places the UI asks a question and cannot carry on without the
--- answer (the schema a tree is being drawn from). Queries the user runs never
--- come through here.
---@param method string
---@param params table|nil
---@param timeout_ms? integer
---@return any result
---@return string|nil err
function M.call(method, params, timeout_ms)
	local done, result, err = false, nil, nil
	M.request(method, params, function(r, e)
		done, result, err = true, r, e
	end)

	local finished = vim.wait(timeout_ms or 15000, function()
		return done
	end, 5)

	if not finished then
		return nil, ("no answer from the engine to `%s` in time"):format(method)
	end
	return result, err
end

--- Route the `result` notifications of one run.
---@param token string
---@param handler fun(params: table)|nil nil stops listening
function M.listen(token, handler)
	state.tokens[token] = handler
end

return M
