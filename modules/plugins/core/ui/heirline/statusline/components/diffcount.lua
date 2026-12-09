-- Diff count: the hunk under the cursor out of the buffer's hunks, `(2/5)`, or `(-/5)` when the
-- cursor is outside a hunk. Only in a diff: a window with 'diff' (vim's own diff, diffview's
-- side by side layouts) or a buffer diffview-plus renders as an inline diff (its `diff1_inline`
-- layout, 'diff' off). Hidden elsewhere and in a diff without hunks.
--
-- The hunks are cached per buffer until its changedtick moves or a diff is updated; a lookup
-- only walks the buffer (`diff_hlID`, the only view on vim's diff) on a miss. Never loads
-- diffview: its inline renderer is only read once something else required it.

---@type table<integer, { tick: integer, hunks: integer[][] }> `{ first, last }` line ranges
local cache = {}

vim.api.nvim_create_autocmd({ "DiffUpdated", "BufWipeout" }, {
	group = vim.api.nvim_create_augroup("statusline_diffcount", { clear = true }),
	callback = function(args)
		if args.event == "BufWipeout" then
			cache[args.buf] = nil
		else
			-- an update of one side changes the hunks of every side of the layout
			cache = {}
		end
	end,
})

--- The lines vim highlights as changed, grouped into hunks.
---@param win integer
---@param bufnr integer
---@return integer[][]
local function diff_hunks(win, bufnr)
	local hunks = {}
	vim.api.nvim_win_call(win, function()
		local count = vim.api.nvim_buf_line_count(bufnr)
		local open
		for lnum = 1, count do
			if vim.fn.diff_hlID(lnum, 1) > 0 then
				open = open or lnum
			elseif open then
				hunks[#hunks + 1] = { open, lnum - 1 }
				open = nil
			end
		end
		if open then
			hunks[#hunks + 1] = { open, count }
		end
	end)
	return hunks
end

--- diffview-plus' inline layout: its hunks are `vim.diff` indices `{ a_start, a_count, b_start,
--- b_count }`, the buffer being the `b` side.
---@param bufnr integer
---@return integer[][]?
local function inline_hunks(bufnr)
	local inline = package.loaded["diffview.scene.inline_diff"]
	local raw = inline and inline.get_hunks(bufnr)
	if not raw then
		return nil
	end
	return vim.tbl_map(function(hunk)
		local start, count = hunk[3], hunk[4]
		return { start, count > 0 and start + count - 1 or start }
	end, raw)
end

---@param win integer
---@param bufnr integer
---@return integer[][]?
local function hunks_of(win, bufnr)
	local tick = vim.api.nvim_buf_get_changedtick(bufnr)
	local hit = cache[bufnr]
	if hit and hit.tick == tick then
		return hit.hunks
	end
	local hunks = inline_hunks(bufnr) or (vim.wo[win].diff and diff_hunks(win, bufnr) or nil)
	if hunks then
		cache[bufnr] = { tick = tick, hunks = hunks }
	end
	return hunks
end

heirline.components.diffcount = {
	-- heirline evaluates `condition` before `init`: the lookup lives here
	---@param self Bar
	condition = function(self)
		local win = vim.api.nvim_get_current_win()
		local hunks = hunks_of(win, vim.api.nvim_win_get_buf(win))
		if not hunks or #hunks == 0 then
			return false
		end
		self.total = #hunks
		self.current = nil
		local line = vim.api.nvim_win_get_cursor(win)[1]
		for i, hunk in ipairs(hunks) do
			if line >= hunk[1] and line <= hunk[2] then
				self.current = i
				break
			end
		end
		return true
	end,
	---@param self Bar
	provider = function(self)
		return ("(%s/%d) "):format(self.current or "-", self.total)
	end,
	---@param self Bar
	hl = function(self)
		return { fg = self.mode_color(), bold = true }
	end,
}
