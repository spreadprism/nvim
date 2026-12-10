--- The cell under the cursor in a float: its whole value (the grid shows a newline as a
--- space, a long value cut to `result.max_width`, a placeholder for the columns of
--- `result.placeholders`), edited there when the grid is editable.
--- The key that opened it closes it (`keymaps.result.open_cell`, `<CR>` / `<Tab>`), as do
--- `q` and leaving the float; an edited value goes back into the grid cell, written with
--- the rest on `:w`.
--- `keymaps.result.view_floating` (`K`) opens the same float formatted (a
--- JSON value pretty-printed), like an LSP hover: the first press shows it and leaves the
--- cursor in the grid (moving it there closes the float), a second press enters it.
--- Both floats are edited the same way when the grid is editable (a pretty-printed JSON
--- value goes back minified). `<C-w>T` in either float opens its text in a new tab: on an
--- editable grid that buffer is the cell, `:w` in it puts the text in the grid cell. As
--- for any cell edit, nothing reaches the database before `:w` in the result pane.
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
---@field view boolean opened as the hover (`view_floating`), formatted
---@field json boolean the text is JSON (pretty-printed when `view`)

---@type Database.CellFloat|nil
local current

-- what closes an unfocused view float from the grid
local augroup = vim.api.nvim_create_augroup("DatabaseCellFloat", { clear = true })

--- JSON without the whitespace between its tokens (strings untouched): a pretty-printed
--- value goes back on one line, its keys and numbers exactly as typed. nil when the text
--- is not valid JSON.
---@param text string
---@return string|nil
local function minify_json(text)
	if not pcall(vim.json.decode, text) then
		return nil
	end
	local out, in_string, escaped = {}, false, false
	for i = 1, #text do
		local c = text:sub(i, i)
		if in_string then
			out[#out + 1] = c
			if escaped then
				escaped = false
			elseif c == "\\" then
				escaped = true
			elseif c == '"' then
				in_string = false
			end
		elseif c == '"' then
			in_string = true
			out[#out + 1] = c
		elseif not c:match("%s") then
			out[#out + 1] = c
		end
	end
	return table.concat(out)
end

---@class Database.CellTarget where an edited text goes: a cell of a grid as it was rendered
---@field grid_buf integer
---@field row integer
---@field column integer
---@field state table the edit state of that render
---@field view boolean
---@field json boolean

--- Put an edited text in its grid cell (`editable.set_cell`, written with the rest on
--- `:w` in the result pane). `NULL` is NULL; JSON shown pretty-printed goes back minified
--- (as typed when it no longer parses: the database will say what is wrong).
---@param target Database.CellTarget
---@param text string
---@return boolean ok
function M.apply_text(target, text)
	local editable = require("database.ui.editable")
	if not vim.api.nvim_buf_is_valid(target.grid_buf) or editable.state(target.grid_buf) ~= target.state then
		vim.notify(
			"[database] The result was redrawn since the cell was opened; the edit was dropped",
			vim.log.levels.WARN
		)
		return false
	end
	local value
	if vim.trim(text) == "NULL" then
		value = vim.NIL
	elseif target.view and target.json then
		value = minify_json(text) or text
	else
		value = text
	end
	local found = M.find(target.grid_buf, target.row, target.column)
	if not found then
		vim.notify("[database] The row of that cell is gone from the grid; the edit was dropped", vim.log.levels.WARN)
		return false
	end
	editable.set_cell(target.grid_buf, found.cell, found.line, value)
	return true
end

--- Close the float, putting an edited value back into the grid.
---@param discard? boolean drop the edit (the grid is being redrawn)
function M.close(discard)
	local open = current
	current = nil
	if not open then
		return
	end
	vim.api.nvim_clear_autocmds({ group = augroup })
	local focused = vim.api.nvim_get_current_win() == open.win

	if not discard and open.editable and vim.api.nvim_buf_is_valid(open.buf) then
		local text = table.concat(vim.api.nvim_buf_get_lines(open.buf, 0, -1, false), "\n")
		if text ~= open.text then
			M.apply_text(open, text)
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
					return {
						line = index - 1,
						cell = { row = row, column = column, from = mark[2], to = mark[3].end_col },
					}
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

--- A value formatted for reading: a JSON document (a json column, or a text that holds
--- an object / array) pretty-printed.
---@param value any
---@param class string|nil
---@return string body
---@return string|nil filetype
local function formatted(value, class)
	local body = parser.display(value)
	if value == nil or value == vim.NIL then
		return body, nil
	end
	if class == "json" or body:match("^%s*[%[{]") then
		local ok, decoded = pcall(vim.json.decode, body, { luanil = { object = false, array = false } })
		if ok and type(decoded) == "table" then
			local ok_encode, pretty = pcall(vim.json.encode, decoded, { indent = "  ", sort_keys = true })
			if ok_encode then
				return pretty, "json"
			end
		end
		return body, class == "json" and "json" or nil
	end
	return body, nil
end

---@class Database.CellOpenOpts
---@field view? boolean the hover, formatted (`keymaps.result.view_floating`)

---@param grid_win integer|nil the result window
---@param opts? Database.CellOpenOpts
function M.toggle(grid_win, opts)
	opts = opts or {}
	if current then
		if opts.view and current.view and vim.api.nvim_win_is_valid(current.win) then
			-- the hover's second press: into the float
			if vim.api.nvim_get_current_win() ~= current.win then
				vim.api.nvim_set_current_win(current.win)
				return
			end
			M.close()
			return
		end
		local same = current.view == (opts.view or false)
		M.close()
		-- the other kind of float: replace it
		if same then
			return
		end
	end
	M.open(grid_win, opts)
end

--- The float's text in a new tab; the float is closed (an edit made in it goes back into
--- the grid, as on any close). On an editable grid the tab's buffer is the cell (`acwrite`:
--- `:w` puts it in the grid cell), otherwise a read-only copy.
function M.to_tab()
	local open = current
	if not (open and vim.api.nvim_buf_is_valid(open.buf)) then
		return
	end
	local lines = vim.api.nvim_buf_get_lines(open.buf, 0, -1, false)
	local filetype = vim.bo[open.buf].filetype
	local data = require("database.ui.result").last_table
	local name = data and data.columns[open.column] or "cell"
	-- an edit made in the float goes into the grid now; the tab carries on from it
	M.close()

	vim.cmd.tabnew()
	local buf = vim.api.nvim_get_current_buf()
	-- the new window takes the float's (the grid's) options: no conceal, the text as it is
	vim.wo.conceallevel = 0
	vim.wo.concealcursor = ""
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].swapfile = false
	if filetype ~= "" then
		vim.bo[buf].filetype = filetype
	end
	pcall(vim.api.nvim_buf_set_name, buf, ("database://%s/row-%d (%d)"):format(name, open.row, buf))

	if open.editable then
		-- the buffer is the cell: `:w` puts it in the grid (the result's `:w` writes it)
		vim.bo[buf].buftype = "acwrite"
		local target = {
			grid_buf = open.grid_buf,
			row = open.row,
			column = open.column,
			state = open.state,
			view = open.view,
			json = open.json,
		}
		vim.api.nvim_create_autocmd("BufWriteCmd", {
			buffer = buf,
			callback = function()
				local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
				if M.apply_text(target, text) then
					vim.bo[buf].modified = false
					vim.notify(
						("[database] %s of row %d set in the grid: :w in the result to apply it"):format(
							name,
							target.row
						)
					)
				end
			end,
		})
	else
		vim.bo[buf].buftype = "nofile"
		vim.bo[buf].modifiable = false
	end
	vim.bo[buf].modified = false
end

---@param grid_win integer|nil
---@param opts? Database.CellOpenOpts
function M.open(grid_win, opts)
	opts = opts or {}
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
		vim.notify(
			"[database] A new row: type its cells on the line, separated by " .. parser.SEPARATOR,
			vim.log.levels.INFO
		)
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
	local view = (data.views or {})[column]
	if override ~= nil and shown_now and vim.trim(shown_now) == vim.trim((parser.cell_text(override, view))) then
		value = override
	elseif shown_now and shown_now ~= parser.grid_text(data, row, column) then
		-- typed in the grid (over a masked cell too: that is what the user wrote)
		value = editable.parse_cell(shown_now)
	end

	local is_cut = data.cut and data.cut[row] and data.cut[row][column]
	local can_edit = cell ~= nil
		and state ~= nil
		and state.editable
		and not state.insert_only
		and not is_cut
		and vim.bo[grid_buf].modifiable

	local class = data.classes and data.classes[column]
	local body, filetype
	if opts.view then
		body, filetype = formatted(value, class)
	else
		-- as it is: what is written back is exactly what the float holds
		body, filetype = parser.display(value), class == "json" and "json" or nil
	end
	local lines = vim.split(body, "\n", { plain = true })

	local buf = vim.api.nvim_create_buf(false, true)
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].modifiable = can_edit
	vim.bo[buf].modified = false
	if filetype then
		vim.bo[buf].filetype = filetype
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
	-- the view is a hover: shown next to the cursor, entered on the second press
	local win = vim.api.nvim_open_win(buf, not opts.view, {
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
	-- a new window takes the grid's options: its conceal (the row ids) would hide the
	-- quotes of a JSON value (the json highlights conceal them)
	vim.wo[win].conceallevel = 0
	vim.wo[win].concealcursor = ""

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
		view = opts.view or false,
		json = filetype == "json",
	}

	-- the key that opened it closes it (the view's: a press inside it, as a hover's would
	-- be, closes it too); `q` always
	local keys = config.get().keymaps.result[opts.view and "view_floating" or "open_cell"]
	keys = type(keys) == "table" and vim.deepcopy(keys) or { keys }
	table.insert(keys, "q")
	for _, key in ipairs(keys) do
		if type(key) == "string" and key ~= "" then
			vim.keymap.set("n", key, function()
				M.close()
			end, { buffer = buf, nowait = true, desc = "Close the cell" })
		end
	end
	if can_edit then
		-- `:w` in the float: the text goes into the grid cell now, the float stays
		vim.bo[buf].buftype = "acwrite"
		pcall(vim.api.nvim_buf_set_name, buf, ("database://%s/row-%d (%d)"):format(data.columns[column], row, buf))
		vim.api.nvim_create_autocmd("BufWriteCmd", {
			buffer = buf,
			callback = function()
				if not (current and current.buf == buf) then
					return
				end
				local now = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
				if now == current.text or M.apply_text(current, now) then
					current.text = now
					vim.bo[buf].modified = false
				end
			end,
		})
	end
	vim.keymap.set("n", "<C-w>T", M.to_tab, { buffer = buf, nowait = true, desc = "Open the cell in a new tab" })
	vim.keymap.set("n", "<C-w><C-t>", M.to_tab, { buffer = buf, nowait = true, desc = "Open the cell in a new tab" })

	if opts.view then
		-- an unfocused hover goes away as soon as the grid's cursor moves, or another buffer
		-- is entered (the float's own excepted: that is the second press)
		vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "InsertEnter" }, {
			group = augroup,
			buffer = grid_buf,
			callback = function()
				if current and current.buf == buf and vim.api.nvim_get_current_win() ~= win then
					M.close()
				end
			end,
		})
		vim.api.nvim_create_autocmd("BufEnter", {
			group = augroup,
			callback = function(ev)
				if ev.buf ~= buf and ev.buf ~= grid_buf and current and current.buf == buf then
					M.close()
				end
			end,
		})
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
