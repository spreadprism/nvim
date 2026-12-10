--- Moving through the result grid a cell at a time (`keymaps.result.right_cell`,
--- `left_cell`, `up_cell`, `down_cell`): the cursor lands on the first character of a
--- cell's text, up / down keep the column. A count repeats the move.
---
--- The cells of a line come from the edit anchors when the grid is editable (they
--- follow every edit, `editable.row_cells`), else from where they were rendered
--- (`result.last_grid`), as long as the line is still what was rendered. A line that is
--- neither (a new row being typed) is moved through like plain text.
local parser = require("database.utils.parser")

local M = {}

---@param buf integer
---@param line integer 0-based
---@return {from: integer, to: integer}[]|nil
local function cells_of(buf, line)
	local cells = require("database.ui.editable").row_cells(buf, line)
	if cells then
		return cells
	end
	local grid = require("database.ui.result").last_grid
	if not grid then
		return nil
	end
	local text = vim.api.nvim_buf_get_lines(buf, line, line + 1, false)[1]
	local id = text and parser.split_id(text)
	if id and grid.lines[id] == text then
		return grid.spans[id]
	end
	return nil
end

--- The column of the cell the cursor is in: the last one starting at or before it (a
--- cell runs from the space before its text to the separator after its padding).
---@param cells {from: integer, to: integer}[]
---@param col integer 0-based byte column
---@return integer index 0 when the cursor is before the first cell
local function cell_index(cells, col)
	local index = 0
	for i, cell in ipairs(cells) do
		if cell.from - 1 <= col then
			index = i
		end
	end
	return index
end

---@param dx integer cells to the right (negative: left)
---@param dy integer lines down (negative: up)
function M.move(dx, dy)
	local win = vim.api.nvim_get_current_win()
	local buf = vim.api.nvim_win_get_buf(win)
	local count = vim.v.count1
	local cursor = vim.api.nvim_win_get_cursor(win)
	local line, col = cursor[1] - 1, cursor[2]
	local cells = cells_of(buf, line)

	if dy ~= 0 then
		local last = vim.api.nvim_buf_line_count(buf) - 1
		local target = math.max(0, math.min(last, line + dy * count))
		local target_cells = cells_of(buf, target)
		local index = cells and math.max(cell_index(cells, col), 1)
		if target == line then
			return
		end
		if index and target_cells and #target_cells > 0 then
			local cell = target_cells[math.min(index, #target_cells)]
			vim.api.nvim_win_set_cursor(win, { target + 1, cell.from })
		else
			vim.cmd(("normal! %d%s"):format(math.abs(target - line), target < line and "k" or "j"))
		end
		return
	end

	if not cells or #cells == 0 then
		vim.cmd(("normal! %d%s"):format(count, dx < 0 and "h" or "l"))
		return
	end
	local index = cell_index(cells, col)
	-- inside a cell but past its start, the first step left goes to its start
	if dx < 0 and index > 0 and col > cells[index].from then
		count = count - 1
	end
	index = math.max(1, math.min(#cells, (index == 0 and (dx > 0 and 0 or 1) or index) + dx * count))
	vim.api.nvim_win_set_cursor(win, { line + 1, cells[index].from })
end

return M
