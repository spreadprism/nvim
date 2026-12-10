--- What crossed the wire between database and the sql client.
---
--- The result pane shows what the client *managed to say*; this records what
--- was actually run. Every execution appends to one in-memory ring as it
--- happens -- the command database spawned, the sql written to its stdin, the
--- stdout it answered with, anything on stderr, and the exit status -- so a
--- failure can be read after the fact instead of being reproduced with a
--- logger turned on.
---
--- Nothing here starts or inspects a process: the executor calls `record`
--- at each step, `database.debug` reads the ring back.

---@class Database.Trace
local M = {}

---@alias Database.Trace.Kind
---| "spawn" the client command, as argv
---| "sent" the sql handed to the client on stdin
---| "received" stdout, after noise stripping
---| "stderr" the client's stderr
---| "exit" exit status, with how long the run took
---| "error" database itself failed before or around the client

---@class Database.Trace.Entry
---@field run integer which execution this belongs to
---@field kind Database.Trace.Kind
---@field text string
---@field time integer epoch milliseconds
---@field conn string|nil connection name, when known

---@type Database.Trace.Entry[]
local entries = {}

local run_id = 0

--- Secrets that must not reach a buffer the user may paste into an issue.
---@param text string
---@return string
function M.redact(text)
	if text == nil or text == "" then
		return text or ""
	end

	-- scheme://user:secret@host
	text = text:gsub("(://[^:/@%s]+:)([^@%s]+)(@)", "%1***%3")
	text = text:gsub("(PGPASSWORD=)[^%s\"']+", "%1***")
	text = text:gsub("(%-%-password=)[^%s\"']+", "%1***")
	-- mysql's -psecret, which is also what shows up in an argv dump. The
	-- frontier keeps it off the tail of `--password`, already masked above.
	text = text:gsub("%f[%-]%-p[^%s\"'=]+", "-p***")

	return text
end

---@return integer run id to pass to `record` for this execution
function M.next_run()
	run_id = run_id + 1
	return run_id
end

--- Append one event. Always on: a failure worth debugging is usually noticed
--- after it happened.
---@param run integer
---@param kind Database.Trace.Kind
---@param text string
---@param conn? string
function M.record(run, kind, text, conn)
	local limit = require("database.config").get().debug.history
	if limit <= 0 then
		return
	end

	local secs, usecs = vim.uv.gettimeofday()
	entries[#entries + 1] = {
		run = run,
		kind = kind,
		text = M.redact(text or ""),
		time = secs * 1000 + math.floor(usecs / 1000),
		conn = conn,
	}

	local excess = #entries - limit
	if excess > 0 then
		-- Keeping the tail: the lines near a failure are the ones that
		-- explain it.
		entries = vim.list_slice(entries, excess + 1)
	end
end

--- Convenience for the common shape: argv as a single readable line.
---@param command string
---@param args string[]|nil
---@return string
function M.command_line(command, args)
	local parts = { command }
	for _, arg in ipairs(args or {}) do
		parts[#parts + 1] = arg
	end
	return table.concat(parts, " ")
end

--- Recorded events, oldest first.
---@return Database.Trace.Entry[]
function M.entries()
	return entries
end

--- Recorded events grouped per execution, oldest run first.
---@return { run: integer, conn: string|nil, entries: Database.Trace.Entry[] }[]
function M.runs()
	local runs, index = {}, {}

	for _, entry in ipairs(entries) do
		local group = index[entry.run]
		if not group then
			group = { run = entry.run, conn = entry.conn, entries = {} }
			index[entry.run] = group
			runs[#runs + 1] = group
		end
		group.conn = group.conn or entry.conn
		group.entries[#group.entries + 1] = entry
	end

	return runs
end

--- Drop everything recorded so far.
function M.clear()
	entries = {}
end

return M
