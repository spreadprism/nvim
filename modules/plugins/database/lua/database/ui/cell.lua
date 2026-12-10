--- The cell under the cursor in a float: its whole value (the grid shows a newline as a
--- space and a long value at its column's width), edited there when the grid is editable.
--- The key that opened it closes it (`keymaps.result.open_cell`, `<CR>` / `<Tab>`), as do
--- `q` and leaving the float; an edited value goes back into the grid cell, written with
--- the rest on `:w`.
local parser = require("database.utils.parser")
local config = require("database.config")

local M = {}

---@class Database.CellFloat
---@field win integer
---@field buf integer
---@field grid_buf integer
---@field grid_win integer
---@field row integer
---@field column integer
---@field text string the value as it was opened
---@field editable boolean
---@field state table the edit state it was opened on

---@type Database.CellFloat|nil
local current

--- Close the float, putting an edited value back into the grid.
---@param discard? boolean drop the edit (the grid is being redrawn)
function M.close(discard)
	local open = current
	current = nil
	if not open then
		return
	end
	local focused = vim.api.nvim_get_current_win() == open.win

	local editable = require("database.ui.editable")

	if not discard and open.editable and vim.api.nvim_buf_is_valid(open.buf) and vim.api.nvim_buf_is_valid(open.grid_buf) then
		local text = table.concat(vim.api.nvim_buf_get_lines(open.buf, 0, -1, false), "\n")
		-- the grid may have been redrawn (another result) while the float was up
		if text ~= open.text and editable.state(open.grid_buf) == open.state then
			local value = vim.trim(text) == "NULL" and vim.NIL or text
			local found = M.find(open.grid_buf, open.row, open.column)
			if found then
				editable.set_cell(open.grid_buf, found.cell, found.line, value)
			else
				vim.notify("[database] The row of that cell is gone from the grid; the edit was dropped", vim.log.levels.WARN)
			end
		end
	end

	if vim.api.nvim_win_is_valid(open.win) then
		pcall(vim.api.nvim_win_close, open.win, true)
	end
	if vim.api.nvim_buf_is_valid(open.buf) then
		pcall(vim.api.nvim_buf_delete, open.buf, { force = true })
	end
	if focused and vim.api.nvim_win_is_valid(open.grid_win) then
		pcall(vim.api.nvim_set_current_win, open.grid_win)
	end
end

--- Where a cell of a row is in the grid now.
---@param grid_buf integer
---@param row integer
---@param column integer
---@return {line: integer, cell: table}|nil
function M.find(grid_buf, row, column)
	local editable = require("database.ui.editable")
	for index, text in ipairs(vim.api.nvim_buf_get_lines(grid_buf, 0, -1, false)) do
		if parser.split_id(text) == row then
			local state = editable.state(grid_buf)
			local mark_id = state and state.anchors and state.anchors[row] and state.anchors[row][column]
			if mark_id then
				local ns = vim.api.nvim_create_namespace("database_cells")
				local mark = vim.api.nvim_buf_get_extmark_by_id(grid_buf, ns, mark_id, { details = true })
				if mark and mark[1] == index - 1 and mark[3] and mark[3].end_row == index - 1 then
					return { line = index - 1, cell = { row = row, column = column, from = mark[2], to = mark[3].end_col } }
				end
			end
			return nil
		end
	end
	return nil
end

--- The column of the grid at a byte column of a line, from the widths (no anchors: a
--- read-only grid, or a row that was moved).
---@param result table
---@param text string
---@param col integer
---@return integer|nil
local function column_from_widths(result, text, col)
	local _, _, hidden = parser.split_id(text)
	local index = parser.column_at(parser.calculate_column_widths(result), col - hidden)
	return index
end

---@param grid_win integer|nil the result window
function M.toggle(grid_win)
	if current then
		M.close()
		return
	end
	M.open(grid_win)
end

---@param grid_win integer|nil
function M.open(grid_win)
	if not grid_win or not vim.api.nvim_win_is_valid(grid_win) then
		return
	end
	local result = require("database.ui.result")
	local editable = require("database.ui.editable")
	local data = result.last_table
	if not data or (config.get().result.style or "table") ~= "table" then
		vim.notify("[database] Cells are opened from the table style", vim.log.levels.WARN)
		return
	end

	local grid_buf = vim.api.nvim_win_get_buf(grid_win)
	local cursor = vim.api.nvim_win_get_cursor(grid_win)
	local line = cursor[1] - 1
	local text = vim.api.nvim_buf_get_lines(grid_buf, line, line + 1, false)[1] or ""
	local row = parser.split_id(text)

	if row == 0 then
		local column = column_from_widths(data, text, cursor[2])
		if column then
			vim.notify(("[database] %s: %s"):format(data.columns[column], data.types[column] or "?"))
		end
		return
	end
	if not row or not data.rows[row] then
		vim.notify("[database] A new row: type its cells on the line, separated by " .. parser.SEPARATOR, vim.log.levels.INFO)
		return
	end

	local state = editable.state(grid_buf)
	local cell = editable.cell_at(grid_buf, line, cursor[2])
	local column = cell and cell.column or column_from_widths(data, text, cursor[2])
	if not column then
		return
	end

	-- the value: as edited in a float before, as typed in the grid, or as read
	local original = data.rows[row][column]
	local value = original
	local override = state and state.overrides and state.overrides[row] and state.overrides[row][column]
	local shown_now = cell and vim.api.nvim_buf_get_text(grid_buf, line, cell.from, line, cell.to, {})[1]
	if override ~= nil and shown_now and vim.trim(shown_now) == vim.trim(parser.sanitize(parser.display(override))) then
		value = override
	elseif shown_now and shown_now ~= parser.sanitize(parser.display(original)) then
		value = editable.parse_cell(shown_now)
	end

	local is_cut = data.cut and data.cut[row] and data.cut[row][column]
	local can_edit = cell ~= nil
		and state ~= nil
		and state.editable
		and not state.insert_only
		and not is_cut
		and vim.bo[grid_buf].modifiable

	local body = parser.display(value)
	local lines = vim.split(body, "\n", { plain = true })

	local buf = vim.api.nvim_create_buf(false, true)
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].modifiable = can_edit
	vim.bo[buf].modified = false
	local class = data.classes and data.classes[column]
	if class == "json" then
		vim.bo[buf].filetype = "json"
	end

	local width = 20
	for _, l in ipairs(lines) do
		width = math.max(width, vim.fn.strdisplaywidth(l) + 1)
	end
	width = math.min(width, math.floor(vim.o.columns * 0.8))
	local height = math.max(1, math.min(#lines, math.floor(vim.o.lines * 0.6)))

	local title = (" %s · %s%s "):format(
		data.columns[column],
		data.types and data.types[column] or "?",
		is_cut and " · cut" or (can_edit and "" or " · read-only")
	)
	local win = vim.api.nvim_open_win(buf, true, {
		relative = "cursor",
		row = 1,
		col = 0,
		width = width,
		height = height,
		style = "minimal",
		border = "rounded",
		title = title,
		title_pos = "left",
	})
	vim.wo[win].wrap = true

	current = {
		win = win,
		buf = buf,
		grid_buf = grid_buf,
		grid_win = grid_win,
		row = row,
		column = column,
		text = body,
		editable = can_edit,
		state = state,
	}

	local keys = config.get().keymaps.result.open_cell
	keys = type(keys) == "table" and vim.deepcopy(keys) or { keys }
	table.insert(keys, "q")
	for _, key in ipairs(keys) do
		if type(key) == "string" and key ~= "" then
			vim.keymap.set("n", key, function()
				M.close()
			end, { buffer = buf, nowait = true, desc = "Close the cell" })
		end
	end

	vim.api.nvim_create_autocmd("WinLeave", {
		buffer = buf,
		once = true,
		callback = function()
			-- after the leave: closing a window inside WinLeave is refused
			vim.schedule(function()
				if current and current.buf == buf then
					M.close()
				end
			end)
		end,
	})
end

return M
