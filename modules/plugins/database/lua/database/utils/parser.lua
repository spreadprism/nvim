--- See lua/database/types.lua for type definitions (Database.QueryResult)

local M = {}

--- The column separator.
---
--- ASCII, not a box-drawing character: `|` is one byte and one display column,
--- so for ASCII data a byte offset equals a screen column. `\u{2502}` is three
--- bytes for one column, which forces every offset calculation to carry two
--- measures from the very first character. Keeping it ASCII confines that
--- divergence to non-ASCII *data* (see `render_row`), and the result survives
--- being yanked into a terminal or a commit message.
M.SEPARATOR = "|"

--- How a value is printed.
---
--- `vim.NIL` rather than a Lua `nil`: a real nil leaves a hole in the row array,
--- so `#row` stops short and every cell after a null falls out of alignment
--- with `columns`.
---@param value any
---@return string
function M.display(value)
	if value == nil or value == vim.NIL then
		return "NULL"
	end

	return tostring(value)
end

--- Make a value safe to put in a buffer line.
---
--- `nvim_buf_set_lines` rejects newlines and carriage returns outright, a tab
--- renders as a variable-width jump, and a control character prints as `^X` --
--- two columns for one byte. Any of them desynchronises width from bytes and
--- destroys the grid.
---@param text string
---@return string
function M.sanitize(text)
	text = text:gsub("\r\n", " "):gsub("[\r\n]", " "):gsub("\t", " ")
	text = text:gsub("%c", " ")

	return text
end

--- What the end of a shortened cell is replaced with (one display cell).
M.ELLIPSIS = "…"

--- The placeholder of a column listed by name only (`result.placeholders.name = { "password" }`).
M.HIDDEN = "•••"

--- Cut `text` to `width` display cells, the last one being `M.ELLIPSIS`.
---@param text string sanitized (one line)
---@param width integer
---@return string
function M.shorten(text, width)
	if width < 1 then
		return ""
	end
	if vim.fn.strdisplaywidth(text) <= width then
		return text
	end
	local keep = width - vim.fn.strdisplaywidth(M.ELLIPSIS)
	local out, used = {}, 0
	for _, char in ipairs(vim.fn.split(text, "\\zs")) do
		local w = vim.fn.strdisplaywidth(char)
		if used + w > keep then
			break
		end
		out[#out + 1] = char
		used = used + w
	end
	return table.concat(out) .. M.ELLIPSIS
end

---@class Database.CellView how a column's cells are shown in the grid
---@field max_width? integer display cells; a longer value is replaced (`placeholder`) or cut
---@field placeholder? string what replaces a value longer than `max_width` (default: cut it)

--- The text of a cell in the grid, and whether it is not the whole value. A value that
--- fits in the column's width is shown as it is; a longer one is replaced by the column's
--- placeholder when it has one (json: `{ ... }`), else cut with `M.ELLIPSIS`. NULL is
--- always shown as NULL.
---@param value any
---@param view? Database.CellView
---@return string text
---@return "placeholder"|"short"|nil masked
function M.cell_text(value, view)
	local text = M.sanitize(M.display(value))
	if not view or value == nil or value == vim.NIL then
		return text, nil
	end
	if view.max_width and vim.fn.strdisplaywidth(text) > view.max_width then
		if view.placeholder then
			return view.placeholder, "placeholder"
		end
		return M.shorten(text, view.max_width), "short"
	end
	return text, nil
end

--- How each column of a result is shown (`result.max_width`, `result.placeholders`).
--- A placeholder (what a value over `max_width` becomes, `M.cell_text`) is picked by the
--- column's name first (`placeholders.name`: a list of names, shown as `M.HIDDEN`, or a
--- map name -> text), then by its kind or type
--- (`placeholders.ft`: `json` is the engine's class of json / jsonb, `jsonb` / `bytea`
--- / ... a type name). Names and types are matched case-insensitively.
---@param result Database.QueryResult
---@param opts { max_width?: integer, placeholders?: { name?: table, ft?: table<string, string> } }
---@return Database.CellView[]
function M.column_views(result, opts)
	local placeholders = opts.placeholders or {}

	local by_name = {}
	for key, value in pairs(placeholders.name or {}) do
		if type(key) == "number" then
			by_name[tostring(value):lower()] = M.HIDDEN
		else
			by_name[tostring(key):lower()] = tostring(value)
		end
	end
	local by_ft = {}
	for key, value in pairs(placeholders.ft or {}) do
		by_ft[tostring(key):lower()] = tostring(value)
	end

	local max_width = tonumber(opts.max_width)
	local views = {}
	for index, name in ipairs(result.columns) do
		local class = (result.classes or {})[index]
		-- `varchar(255)` is a `varchar`
		local type_name = tostring((result.types or {})[index] or ""):lower():gsub("%s*%(.*$", "")
		local placeholder = by_name[tostring(name):lower()] or (class and by_ft[class:lower()]) or by_ft[type_name]
		views[index] = { max_width = max_width and max_width > 0 and max_width or nil, placeholder = placeholder }
	end
	return views
end

--- Lay out the cells of a table result as the grid shows them: `shown[row][col]` (the
--- header is `shown[0]`, cut to the width like any cell) and `masked[row][col]` for a
--- cell that is not its whole value. Widths, rendering and editing all read these.
---@param result Database.QueryResult
---@param views Database.CellView[]
function M.mask(result, views)
	local shown, masked = {}, {}
	shown[0] = {}
	for col, name in ipairs(result.columns) do
		local text = M.sanitize(M.display(name))
		local width = views[col] and views[col].max_width
		shown[0][col] = width and M.shorten(text, width) or text
	end
	for row, cells in ipairs(result.rows) do
		shown[row], masked[row] = {}, {}
		for col = 1, #result.columns do
			shown[row][col], masked[row][col] = M.cell_text(cells[col], views[col])
		end
	end
	result.views, result.shown, result.masked = views, shown, masked
end

--- The text a cell of a row shows (row 0: the header), masked or not.
---@param result Database.QueryResult
---@param row integer
---@param col integer
---@return string
function M.grid_text(result, row, col)
	if result.shown and result.shown[row] then
		return result.shown[row][col] or ""
	end
	if row == 0 then
		return M.sanitize(M.display(result.columns[col]))
	end
	return M.sanitize(M.display((result.rows[row] or {})[col]))
end

--- Render one row, and report where each cell landed.
---
--- Each cell is padded to its column width and carries a space on *both* sides;
--- columns are joined with a single separator and nothing else. The space you
--- see either side of the pipe belongs to the neighbouring cells.
---
--- The spans come back with the line because this is the only place that knows
--- the layout: padding is measured in display cells, while extmarks and
--- `nvim_buf_get_text` are addressed in bytes. Having callers re-derive the
--- geometry is how highlights end up a character off.
---@param cells any[]
---@param widths number[]
---@return string line
---@return {from: number, to: number}[] spans Byte offsets, 0-indexed, `to` exclusive
function M.render_row(cells, widths)
	local out = {}
	local spans = {}
	local bytes = 0

	for index, cell in ipairs(cells) do
		local text = M.sanitize(M.display(cell))
		local pad = math.max((widths[index] or 0) - vim.fn.strdisplaywidth(text), 0)

		-- `to` excludes the padding: the spaces between a short value and the
		-- separator belong to no cell, and a number should not have a
		-- highlighted tail.
		spans[index] = { from = bytes + 1, to = bytes + 1 + #text }

		table.insert(out, (" %s%s "):format(text, string.rep(" ", pad)))
		bytes = bytes + 1 + #text + pad + 1 + #M.SEPARATOR
	end

	return table.concat(out, M.SEPARATOR), spans
end

--- Row ids, the oil / fyler trick: every line of the grid starts with `/<id> `, hidden by
--- conceal (`ui/rowid`). The id is the row's index in the page (zero-padded to one width,
--- so the hidden part is as long on every line), 0 on the header. A line keeps its id
--- however it moves, so editing never has to guess which row a line is: an id gone is a
--- deleted row, a line without one is a new row.
---@param id integer
---@param digits integer
---@return string
function M.id_prefix(id, digits)
	return ("/%0" .. digits .. "d "):format(id)
end

--- The id of a grid line and the text after it.
---@param line string
---@return integer|nil id
---@return string content
---@return integer length bytes of the prefix (0 without an id)
function M.split_id(line)
	local id, rest = line:match("^/(%d+) ()")
	if not id then
		return nil, line, 0
	end
	return tonumber(id), line:sub(rest), rest - 1
end

--- The inverse of the offset walk: which column is a byte column inside?
---@param widths number[]
---@param col number 0-indexed byte column, as `nvim_win_get_cursor` reports it
---@return number|nil index, number|nil from, number|nil to
function M.column_at(widths, col)
	local column = 0

	for index = 1, #widths do
		local from = column + 1
		local to = from + widths[index]

		if col < to + 1 then
			return index, from, to
		end

		column = to + 1 + #M.SEPARATOR
	end

	return nil
end

--- A result of the engine as the table the UI works on.
---
--- The engine sends a cell as text, or JSON null for SQL NULL, which decodes to
--- `vim.NIL`: exactly the row shape the grid has always used. `classes` is new:
--- the kind of each column, from its real type rather than guessed from text.
---@param result table one `result` of the engine (a page: `rows` is the page)
---@return Database.QueryResult
function M.from_engine(result)
	local columns, types, classes = {}, {}, {}
	for index, column in ipairs(result.columns or {}) do
		columns[index] = column.name
		types[index] = column.type
		classes[index] = column.class
	end

	local cut = {}
	for _, mark in ipairs(type(result.cut) == "table" and result.cut or {}) do
		-- 0-based [row, column] from the engine
		cut[mark[1] + 1] = cut[mark[1] + 1] or {}
		cut[mark[1] + 1][mark[2] + 1] = true
	end

	return {
		columns = columns,
		types = types,
		classes = classes,
		rows = result.rows or {},
		row_count = #(result.rows or {}),
		cut = cut,
		raw = "",
	}
end

--- A value as JSON would hold it: a number stays a number, a json column is
--- embedded as the document it is, NULL is null, the rest are strings.
---@param cell any
---@param class string|nil
---@return any
function M.json_value(cell, class)
	if cell == nil or cell == vim.NIL then
		return vim.NIL
	end
	if class == "number" then
		local number = tonumber(cell)
		-- past 2^53 a double no longer holds the digits: keep the text
		if number and (math.abs(number) < 2 ^ 53 or not tostring(cell):match("^%-?%d+$")) then
			return number
		end
	elseif class == "boolean" then
		if cell == "t" or cell == "true" or cell == "1" then
			return true
		elseif cell == "f" or cell == "false" or cell == "0" then
			return false
		end
	elseif class == "json" then
		local ok, decoded = pcall(vim.json.decode, cell)
		if ok then
			return decoded
		end
	end
	return cell
end

--- Lay a table out in one of the non-grid styles.
---
--- The styled result keeps the table's `columns` and counts its rows, but its
--- `rows` are the lines to show and `raw` is those lines joined.
---@param table_result Database.QueryResult
---@param style? Database.ResultStyle "table" (default), "json", "raw", "vertical", "markdown"
---@return Database.QueryResult
function M.style(table_result, style)
	if style == nil or style == "table" then
		return table_result
	end

	local result = {
		columns = table_result.columns,
		types = table_result.types,
		classes = table_result.classes,
		rows = {},
		row_count = #table_result.rows,
		raw = "",
	}
	local lines = {}

	if style == "raw" then
		-- there is no client output to show: tab-separated, header first
		table.insert(lines, table.concat(table_result.columns, "\t"))
		for _, row in ipairs(table_result.rows) do
			local cells = {}
			for i = 1, #table_result.columns do
				cells[i] = M.sanitize(M.display(row[i]))
			end
			table.insert(lines, table.concat(cells, "\t"))
		end
	elseif style == "json" then
		table.insert(lines, "[")
		for idx, row in ipairs(table_result.rows) do
			-- keys in column order: an encoded table would shuffle them
			local fields = {}
			for i, col in ipairs(table_result.columns) do
				local ok, value = pcall(vim.json.encode, M.json_value(row[i], (table_result.classes or {})[i]))
				fields[i] = vim.json.encode(col) .. ": " .. (ok and value or "null")
			end
			local suffix = idx < #table_result.rows and "," or ""
			table.insert(lines, "  {" .. table.concat(fields, ", ") .. "}" .. suffix)
		end
		table.insert(lines, "]")
	elseif style == "vertical" then
		local col_width = 0
		for _, col in ipairs(table_result.columns) do
			col_width = math.max(col_width, #col)
		end

		for idx, row in ipairs(table_result.rows) do
			table.insert(lines, string.format("-[ RECORD %d ]%s", idx, string.rep("-", 16)))
			for i, col in ipairs(table_result.columns) do
				local padded = col .. string.rep(" ", col_width - #col)
				table.insert(lines, string.format("%s | %s", padded, M.sanitize(M.display(row[i]))))
			end
		end
	elseif style == "markdown" then
		local widths = M.calculate_column_widths(table_result)

		local header_parts = {}
		for i, col in ipairs(table_result.columns) do
			table.insert(header_parts, " " .. col .. string.rep(" ", widths[i] - vim.fn.strdisplaywidth(col)) .. " ")
		end
		table.insert(lines, "|" .. table.concat(header_parts, "|") .. "|")

		local sep_parts = {}
		for _, w in ipairs(widths) do
			table.insert(sep_parts, string.rep("-", w + 2))
		end
		table.insert(lines, "|" .. table.concat(sep_parts, "|") .. "|")

		for _, row in ipairs(table_result.rows) do
			local row_parts = {}
			for i = 1, #table_result.columns do
				local text = M.sanitize(M.display(row[i]))
				local w = widths[i] or vim.fn.strdisplaywidth(text)
				table.insert(
					row_parts,
					" " .. text .. string.rep(" ", math.max(w - vim.fn.strdisplaywidth(text), 0)) .. " "
				)
			end
			table.insert(lines, "|" .. table.concat(row_parts, "|") .. "|")
		end
	end

	result.raw = table.concat(lines, "\n")
	for _, line in ipairs(lines) do
		table.insert(result.rows, { line })
	end
	return result
end

---@param result Database.QueryResult
---@return number[] Column widths
function M.calculate_column_widths(result)
	local widths = {}

	-- Measured in DISPLAY CELLS, not bytes, and through `display` so a header is
	-- measured exactly as it will be printed. `#"Jose\u{301}"` is 5 bytes for 4
	-- columns; pad by byte length and every separator after it shifts left.
	-- A masked grid (`M.mask`) is measured by what it shows.
	if result.shown then
		for row = 0, #result.rows do
			for i, text in ipairs(result.shown[row] or {}) do
				widths[i] = math.max(widths[i] or 0, vim.fn.strdisplaywidth(text))
			end
		end
		return widths
	end

	for i, col in ipairs(result.columns) do
		widths[i] = vim.fn.strdisplaywidth(M.sanitize(M.display(col)))
	end

	for _, row in ipairs(result.rows) do
		for i, cell in ipairs(row) do
			widths[i] = math.max(widths[i] or 0, vim.fn.strdisplaywidth(M.sanitize(M.display(cell))))
		end
	end

	return widths
end

return M
