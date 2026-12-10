--- Everything database said to the sql client, and everything it said back.
---
--- The result pane shows the parsed answer; this shows the traffic. Each
--- execution -- from the editor, the sidebar's schema queries, an editable
--- grid write, a replay from history -- records the command it spawned, the
--- sql on stdin, the stdout, the stderr and the exit status, so an error can
--- be read after the fact instead of reproduced.
---
---     :Database debug
---     require("database").debug()
---
--- Each line is one event:
---
---     09:05:11.412 $ psql postgresql://me:***@localhost/app  (url: …)
---     09:05:11.413 > SELECT * FROM nope;
---     09:05:11.520 ! ERROR:  relation "nope" does not exist
---     09:05:11.521 x exit 1 in 109ms
---
--- `config.debug.history` caps how many events are kept (the tail) and
--- `config.debug.runs` how many executions are shown.

local trace = require("database.core.trace")

---@class Database.Debug
local M = {}

M.BUFNAME = "database://debug"

--- Glyph in front of each line, so a grep can pick one direction out.
---@type table<Database.Trace.Kind, string>
local MARKERS = {
	spawn = "$",
	sent = ">",
	received = "<",
	stderr = "!",
	exit = "x",
	error = "E",
}

---@param time integer epoch milliseconds
---@return string
local function stamp(time)
	return string.format("%s.%03d", os.date("%H:%M:%S", math.floor(time / 1000)), time % 1000)
end

--- One event, as buffer lines: multi-line payloads stay whole, indented under
--- their own timestamp rather than cut to one row.
---@param entry Database.Trace.Entry
---@return string[]
local function entry_lines(entry)
	local prefix = stamp(entry.time) .. " " .. (MARKERS[entry.kind] or "?") .. " "
	local pad = string.rep(" ", #prefix)

	local lines = {}
	for index, part in ipairs(vim.split(vim.trim(entry.text), "\n", { plain = true })) do
		lines[#lines + 1] = (index == 1 and prefix or pad) .. part
	end

	if #lines == 0 then
		lines[1] = prefix
	end
	return lines
end

--- Header for one execution: when, against what, and how it ended.
---@param run { run: integer, conn: string|nil, entries: Database.Trace.Entry[] }
---@return string
local function run_header(run)
	local first = run.entries[1]
	local status = "no exit recorded"

	for _, entry in ipairs(run.entries) do
		if entry.kind == "exit" then
			status = entry.text
		elseif entry.kind == "error" then
			status = "database error"
		end
	end

	return string.format(
		"## #%d %s [%s] %s",
		run.run,
		run.conn and ("on " .. run.conn) or "",
		status,
		first and os.date("%Y-%m-%d %H:%M:%S", math.floor(first.time / 1000)) or ""
	)
end

--- The whole dump: one section per execution, newest last.
---@param opts? { runs?: integer }
---@return string[]
function M.lines(opts)
	opts = opts or {}
	local cfg = require("database.config").get()

	local lines = {
		"# database debug — " .. os.date("%Y-%m-%d %H:%M:%S"),
		"",
		"# $ request   > sent text   < answer   ! error   x done   E engine failure",
		"# engine: " .. require("database.core.client").engine_path(),
	}

	local runs = trace.runs()
	if #runs == 0 then
		lines[#lines + 1] = ""
		lines[#lines + 1] = "No query has been executed yet."
		return lines
	end

	-- The tail is what explains a failure, so an overlong session shows its
	-- most recent runs rather than its first ones.
	local limit = opts.runs or cfg.debug.runs
	if limit > 0 and #runs > limit then
		runs = vim.list_slice(runs, #runs - limit + 1)
	end

	for _, run in ipairs(runs) do
		lines[#lines + 1] = ""
		lines[#lines + 1] = run_header(run)
		for _, entry in ipairs(run.entries) do
			vim.list_extend(lines, entry_lines(entry))
		end
	end

	return lines
end

--- Open the dump in a new tab. The buffer is a snapshot: `R` rebuilds it,
--- `C` throws the recorded traffic away.
---@param opts? { runs?: integer }
---@return integer buf
function M.open(opts)
	local existing = vim.fn.bufnr(M.BUFNAME)
	if existing ~= -1 then
		pcall(vim.api.nvim_buf_delete, existing, { force = true })
	end

	local buf = vim.api.nvim_create_buf(true, true)
	vim.bo[buf].buftype = "nofile"
	vim.bo[buf].swapfile = false
	vim.bo[buf].filetype = "database_debug"
	pcall(vim.api.nvim_buf_set_name, buf, M.BUFNAME)

	local function render()
		local lines = M.lines(opts)
		vim.bo[buf].modifiable = true
		vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
		vim.bo[buf].modifiable = false
		vim.bo[buf].modified = false
		return lines
	end

	local lines = render()

	vim.keymap.set("n", "R", function()
		render()
	end, { buffer = buf, desc = "database: refresh debug dump" })

	vim.keymap.set("n", "C", function()
		trace.clear()
		render()
	end, { buffer = buf, desc = "database: clear recorded traffic" })

	vim.keymap.set("n", "q", function()
		pcall(vim.api.nvim_buf_delete, buf, { force = true })
	end, { buffer = buf, desc = "database: close debug dump" })

	vim.cmd("tabnew")
	vim.api.nvim_win_set_buf(vim.api.nvim_get_current_win(), buf)
	vim.api.nvim_win_set_cursor(0, { #lines, 0 })

	return buf
end

return M
