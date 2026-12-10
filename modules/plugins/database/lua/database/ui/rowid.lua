--- The hidden row ids of the grid (`parser.id_prefix`): conceal them, keep the cursor out of
--- them, and leave them out of what `y` yanks.
local M = {}

-- vim regex of the prefix, for the conceal match
local PATTERN = [[^/\d\+ ]]

--- Hide the ids in `win` (true) or stop hiding them (false: a style without ids).
--- Window-local: the match and 'conceallevel' belong to the window, not to the buffer.
---@param win integer|nil
---@param enabled boolean
function M.conceal(win, enabled)
	if not win or not vim.api.nvim_win_is_valid(win) then
		return
	end

	local id = vim.w[win].database_rowid_match
	if enabled then
		if not id then
			vim.w[win].database_rowid_match = vim.fn.matchadd("Conceal", PATTERN, 10, -1, { window = win, conceal = "" })
		end
		vim.wo[win].conceallevel = 3
		-- concealed on the cursor line too, in every mode: the id is never text to edit
		vim.wo[win].concealcursor = "nvic"
	else
		if id then
			pcall(vim.fn.matchdelete, id, win)
			vim.w[win].database_rowid_match = nil
		end
		vim.wo[win].conceallevel = 0
		vim.wo[win].concealcursor = ""
	end
end

--- Move the cursor past the id when it lands inside it (`0`, `I`, a click).
---@param win integer
local function clamp(win)
	local cursor = vim.api.nvim_win_get_cursor(win)
	local line = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), cursor[1] - 1, cursor[1], false)[1]
	if not line then
		return
	end
	local _, _, length = require("database.utils.parser").split_id(line)
	if length > 0 and cursor[2] < length then
		pcall(vim.api.nvim_win_set_cursor, win, { cursor[1], length })
	end
end

--- The registers a yank into `regname` filled.
---@param regname string
---@return string[]
local function yank_targets(regname)
	if regname ~= "" then
		return { regname }
	end
	local targets = { '"', "0" }
	local clipboard = vim.o.clipboard
	if clipboard:find("unnamedplus", 1, true) then
		table.insert(targets, "+")
	elseif clipboard:find("unnamed", 1, true) then
		table.insert(targets, "*")
	end
	return targets
end

--- A yank without the ids: what lands in another buffer or the clipboard is the grid as
--- shown, and a yanked row put back in the grid is a new row (a copy), not the same row
--- twice. A delete keeps them (`dd` then `p` moves a row: still the same row).
---@param buf integer
local function strip_yank(buf)
	local event = vim.v.event
	if event.operator ~= "y" then
		return
	end

	-- only lines yanked from their start carry an id: a charwise yank from the middle of
	-- a line keeps its first line as it is
	local start_col = vim.api.nvim_buf_get_mark(buf, "[")[2]
	local blockwise = event.regtype:sub(1, 1) == "\22"
	local changed = false
	local lines = {}
	for index, line in ipairs(event.regcontents) do
		local from_start = start_col == 0 or (index > 1 and not blockwise)
		local stripped = from_start and line:gsub("^/%d+ ", "", 1) or line
		changed = changed or stripped ~= line
		lines[index] = stripped
	end
	if not changed then
		return
	end

	for _, register in ipairs(yank_targets(event.regname or "")) do
		pcall(vim.fn.setreg, register, lines, event.regtype)
	end
end

--- The autocommands of a grid buffer: cursor clamp and yank stripping. Idempotent.
---@param buf integer
function M.attach(buf)
	local group = vim.api.nvim_create_augroup(("DatabaseRowId%d"):format(buf), { clear = true })

	vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
		group = group,
		buffer = buf,
		callback = function()
			local win = vim.api.nvim_get_current_win()
			if vim.api.nvim_win_get_buf(win) == buf then
				clamp(win)
			end
		end,
	})

	vim.api.nvim_create_autocmd("TextYankPost", {
		group = group,
		buffer = buf,
		callback = function()
			strip_yank(buf)
		end,
	})
end

--- Stop: the buffer shows something without ids.
---@param buf integer
function M.detach(buf)
	pcall(vim.api.nvim_del_augroup_by_name, ("DatabaseRowId%d"):format(buf))
end

return M
