-- worktrunk (./init.lua): move the buffer list to the worktree just switched to.
--   1. every listed buffer of the old worktree is deleted (unsaved ones are kept, with a warning);
--   2. the current buffer's counterpart in the new worktree is opened when it exists, the cursor
--      on the line with the same text (else the same line number);
--   3. otherwise an empty buffer.
-- A fyler window (`fyler-file:///<dir>`) follows to the same directory of the new worktree.
-- Loaded on first use by ./init.lua (`lib.load("buffers")`).
local lib = ...

local M = {}

---@param path? string
---@return string?
local function normalize(path)
	if path == nil or path == "" then
		return nil
	end
	return (vim.fs.normalize(vim.fn.fnamemodify(path, ":p")):gsub("/+$", ""))
end

--- `fyler-file:///abs/path` -> `"fyler-file://"`, `"/abs/path"`; a plain file has no scheme.
---@param name? string
---@return string scheme, string? path
local function split_scheme(name)
	if name == nil or name == "" then
		return "", nil
	end
	local scheme, rest = name:match("^(%a[%w+.-]*://)(.*)$")
	if scheme and rest:sub(1, 1) == "/" then
		return scheme, rest
	end
	return "", name
end

--- `path` relative to `root`, nil outside of it ("" for the root itself).
---@param path? string
---@param root? string
---@return string?
local function relative(path, root)
	path, root = normalize(path), normalize(root)
	if not path or not root then
		return nil
	end
	if path == root then
		return ""
	end
	return vim.startswith(path, root .. "/") and path:sub(#root + 2) or nil
end

--- The counterpart of `name` (a buffer name) in `new_root`, if it exists on disk.
---@param name string
---@param old_root string
---@param new_root string
---@return string? scheme, string? path
local function counterpart(name, old_root, new_root)
	local scheme, path = split_scheme(name)
	local rel = relative(path, old_root)
	-- the root itself only means something for a directory view (fyler)
	if not rel or (rel == "" and scheme == "") then
		return nil
	end
	local candidate = rel == "" and new_root or (new_root .. "/" .. rel)
	local stat = vim.uv.fs_stat(candidate)
	if stat and (stat.type == "file" or (scheme ~= "" and stat.type == "directory")) then
		return scheme, candidate
	end
end

--- Where the cursor lands in `lines`: the nearest line with the exact same text, else the same
--- line number (clamped). A blank line matches everywhere, so it says nothing.
---@param cursor { line: integer, col: integer, text?: string }
---@param lines string[]
---@return integer line, boolean exact
local function locate(cursor, lines)
	if cursor.text and vim.trim(cursor.text) ~= "" then
		local best
		for i, line in ipairs(lines) do
			if line == cursor.text and (not best or math.abs(i - cursor.line) < math.abs(best - cursor.line)) then
				best = i
			end
		end
		if best then
			return best, true
		end
	end
	return math.min(cursor.line, math.max(#lines, 1)), false
end

---@param win integer
---@param cursor { line: integer, col: integer, text?: string }
local function restore(win, cursor)
	local lines = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false)
	local line = locate(cursor, lines)
	pcall(vim.api.nvim_win_set_cursor, win, { line, math.max(math.min(cursor.col, #(lines[line] or "")), 0) })
end

--- Move the buffer list from `old_root` to `new_root`.
---@param old_root? string
---@param new_root? string
function M.migrate(old_root, new_root)
	old_root, new_root = normalize(old_root), normalize(new_root)
	if not old_root or not new_root or old_root == new_root then
		return
	end

	-- a switch started from a prompt can still be in insert mode
	if vim.fn.mode():sub(1, 1) == "i" then
		vim.cmd.stopinsert()
	end

	local stale = {}
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		local _, path = split_scheme(vim.api.nvim_buf_get_name(buf))
		if vim.bo[buf].buflisted and relative(path, old_root) then
			stale[#stale + 1] = buf
		end
	end

	-- land outside the old worktree first, so deleting its buffers never drops us into an
	-- arbitrary leftover one
	local win = vim.api.nvim_get_current_win()
	local scheme, target = counterpart(vim.api.nvim_buf_get_name(0), old_root, new_root)
	if target and vim.bo.filetype == "fyler_finder" then
		-- its buffer name is not something `:edit` can open
		vim.cmd(("Fyler root_path=%s"):format(vim.fn.fnameescape(target)))
	elseif target then
		local line, col = unpack(vim.api.nvim_win_get_cursor(win))
		local cursor = { line = line, col = col, text = vim.api.nvim_get_current_line() }
		vim.cmd.edit(vim.fn.fnameescape(scheme .. target))
		restore(win, cursor)
	else
		vim.cmd.enew()
	end
	local landing = vim.api.nvim_get_current_buf()

	local kept = 0
	for _, buf in ipairs(stale) do
		if buf ~= landing and vim.api.nvim_buf_is_valid(buf) then
			if vim.bo[buf].modified then
				kept = kept + 1
			else
				pcall(vim.api.nvim_buf_delete, buf, {})
			end
		end
	end
	if kept > 0 then
		lib.notify(
			("kept %d unsaved buffer%s from the previous worktree"):format(kept, kept == 1 and "" or "s"),
			vim.log.levels.WARN
		)
	end
end

return M
