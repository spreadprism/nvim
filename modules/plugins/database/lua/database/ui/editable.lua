local provenance = require("database.core.provenance")
local dialect = require("database.core.dialect")
local parser = require("database.utils.parser")
local schema = require("database.core.schema")
local executor = require("database.core.executor")

--- Editing the result grid in place.
---
--- Two problems make this hard, and everything here is about them:
---   * **provenance** -- which row of which table is this line? (`core/provenance`)
---   * **drift** -- once the user types, the byte offsets recorded at render
---     time no longer describe the text.
---
--- Which row a line is comes from its hidden id (`parser.id_prefix`, the oil /
--- fyler trick): a line keeps it however it moves, a line without one is new,
--- an id on no line is a deleted row (`M.scan`).
---
--- Drift is solved with extmarks. Re-deriving the columns from the text is
--- unsafe because a value may contain the separator, so each cell is anchored
--- at render time and Neovim maintains its position through every edit. Only a
--- row moved with `dd` / `p` (its anchors left behind) or a new row is read by
--- the separators.
---@class Database.Editable
local M = {}

--- Cell anchors live in their own namespace: highlights are cleared and rebuilt
--- on every repaint, but anchors must survive until the result is replaced.
local NS_CELL = vim.api.nvim_create_namespace("database_cells")

---@class Database.EditState
---@field buf number
---@field url string
---@field conn_name string|nil
---@field db_type string
---@field query string
---@field editable boolean the grid can be written back (cells, deleted rows, new rows)
---@field insert_only string|nil why rows can only be added: the key is not in the result
---@field reason string|nil
---@field table_name string|nil
---@field schema string|nil
---@field keys string[]|nil
---@field result Database.QueryResult|nil Values as rendered, for comparison
---@field header_offset number 1 when a header line was rendered
---@field anchors number[][]|nil anchors[row][col] = extmark id
---@field overrides table<number, table<number, string|userdata>>|nil values set in the cell float, whole

---@type table<number, Database.EditState>
local states = {}

---@param buf number
---@return Database.EditState|nil
function M.state(buf)
	return states[buf]
end

--- The inverse of `parser.display`.
---
--- Two round-trip ambiguities the user cannot otherwise resolve, both of which
--- are documented: the exact unquoted text `NULL` means SQL NULL, so a literal
--- 'NULL' string cannot be typed into the grid; and padding is stripped on read,
--- so a value cannot end in a space.
---@param text string
---@return string|userdata
function M.parse_cell(text)
	local trimmed = vim.trim(text)

	if trimmed == "NULL" then
		return vim.NIL
	end

	return trimmed
end

--- Decide whether a rendered result may be written back to.
---@param query string
---@param url string
---@param db_type string
---@param result Database.QueryResult
---@param conn_name string|nil
---@return Database.EditState
function M.analyze(query, url, db_type, result, conn_name)
	local state = {
		url = url,
		conn_name = conn_name,
		db_type = db_type,
		query = query,
		editable = false,
		result = result,
	}

	local analysis = provenance.analyze(query)
	if not analysis.editable then
		state.reason = analysis.reason
		return state
	end

	-- PostgreSQL folds an unquoted name to lower case: `Users` in the query is
	-- the table `users`, and the statements below quote what they name.
	local table_name, schema_name = analysis.table_name, analysis.schema
	if db_type == "postgres" then
		table_name = table_name and table_name:lower()
		schema_name = schema_name and schema_name:lower()
	end

	local table_columns = schema.get_columns(url, table_name, schema_name)
	if db_type == "postgres" and #(table_columns or {}) == 0 and analysis.table_name ~= table_name then
		-- a name created quoted keeps its case: `"Users"`
		table_name, schema_name = analysis.table_name, analysis.schema
		table_columns = schema.get_columns(url, table_name, schema_name)
	end
	local keys, reason = provenance.resolve_keys(analysis, table_columns, result.columns)

	state.table_name = table_name
	state.schema = schema_name

	if not keys then
		-- A new row needs no key to be found by: the grid still takes inserts,
		-- it just cannot point at an existing row. Anything that is not about
		-- the key (no table at all) keeps it read-only.
		if #(table_columns or {}) > 0 and (reason or ""):match("primary key") then
			state.editable = true
			state.insert_only = reason
			return state
		end
		state.reason = reason
		return state
	end

	state.editable = true
	state.keys = keys

	return state
end

--- Anchor every cell so its position survives the user's edits.
---@param buf number
---@param state Database.EditState
---@param spans {from: number, to: number}[][] From `parser.render_row`
---@param header_offset number 1 when a header line was rendered
function M.attach(buf, state, spans, header_offset)
	M.detach(buf)

	state.buf = buf
	state.header_offset = header_offset
	states[buf] = state

	if not state.editable then
		return
	end

	local anchors = {}

	for row_idx = 1, #state.result.rows do
		local line = row_idx - 1 + header_offset
		local row_spans = spans[line + 1] or {}
		local row_anchors = {}

		for col_idx = 1, #state.result.columns do
			local span = row_spans[col_idx]
			if span then
				row_anchors[col_idx] = vim.api.nvim_buf_set_extmark(buf, NS_CELL, line, span.from, {
					end_col = span.to,
					-- The start stays put when text is inserted at `from` and the
					-- end moves right as text is inserted before it, so the mark
					-- grows to contain whatever is typed inside the cell while
					-- refusing edits made strictly before it (which belong to the
					-- previous cell's padding or to the separator).
					right_gravity = false,
					end_right_gravity = true,
				})
			end
		end

		anchors[row_idx] = row_anchors
	end

	state.anchors = anchors
end

---@param buf number
function M.detach(buf)
	if buf and vim.api.nvim_buf_is_valid(buf) then
		pcall(vim.api.nvim_buf_clear_namespace, buf, NS_CELL, 0, -1)
	end

	states[buf] = nil
end

---@class Database.DirtyCell
---@field row number Index into result.rows
---@field column number Index into result.columns
---@field value string|userdata

---@class Database.NewRow
---@field line number 1-based buffer line
---@field values (string|userdata)[] one per result column: a string, `vim.NIL`, or "" for the column's default

--- Split the text of a line by the separator, the way a typed row is read: `ada | 36` is
--- two cells. A value containing the separator cannot be read this way.
---@param text string the line without its id
---@param ncols number
---@return string[]|nil cells untrimmed
---@return string|nil err
local function split_cells(text, ncols)
	local cells = vim.split(text, parser.SEPARATOR, { plain = true })
	-- a trailing separator after the last cell is not one more cell
	if #cells == ncols + 1 and vim.trim(cells[#cells]) == "" then
		cells[#cells] = nil
	end
	if #cells ~= ncols then
		return nil,
			("has %d value%s for %d column%s (cells are separated by %q)"):format(
				#cells,
				#cells == 1 and "" or "s",
				ncols,
				ncols == 1 and "" or "s",
				parser.SEPARATOR
			)
	end
	return cells, nil
end

--- Split a line the user added into its values.
---@param text string the line, with or without an id
---@param ncols number
---@return (string|userdata)[]|nil values
---@return string|nil err
function M.parse_new_row(text, ncols)
	local _, content = parser.split_id(text)
	local cells, err = split_cells(content, ncols)
	if not cells then
		return nil, err
	end

	local values = {}
	for i, cell in ipairs(cells) do
		values[i] = M.parse_cell(cell)
	end
	return values, nil
end

--- The text of each cell of a row on `line`, from its anchors when they are all still on
--- that line (exact, whatever the values contain), else from the separators (the row was
--- moved with `dd` / `p`, which drops the anchors).
---@param buf number
---@param state Database.EditState
---@param row_idx number
---@param line number 0-based
---@param content string the line without its id
---@return string[]|nil texts
---@return boolean|string anchored, or the error
local function row_texts(buf, state, row_idx, line, content)
	local ncols = #state.result.columns
	local anchors = state.anchors and state.anchors[row_idx] or {}
	local texts = {}

	for col_idx = 1, ncols do
		local id = anchors[col_idx]
		local mark = id and vim.api.nvim_buf_get_extmark_by_id(buf, NS_CELL, id, { details = true })
		if not (mark and mark[1] == line and mark[3] and mark[3].end_row == line and mark[3].end_col) then
			texts = nil
			break
		end
		local ok, text = pcall(vim.api.nvim_buf_get_text, buf, line, mark[2], line, mark[3].end_col, {})
		if not ok then
			texts = nil
			break
		end
		texts[col_idx] = text[1] or ""
	end
	if texts then
		return texts, true
	end

	local cells, err = split_cells(content, ncols)
	if not cells then
		return nil, err
	end
	return cells, false
end

---@class Database.Scan
---@field dirty Database.DirtyCell[]
---@field deleted number[] row indices
---@field added Database.NewRow[]

--- Read the buffer back, line by line, by row id (`parser.split_id`):
---   * a line with the id of a row is that row: its cells are compared with the values
---     rendered; the first line with an id wins, a copy of it (`yyp` keeps nothing, but
---     a put of a deleted line twice does) is a new row;
---   * a row whose id is on no line was deleted;
---   * a line without an id is a new row, read by the separators;
---   * the header (id 0) and blank lines are nothing.
---@param buf number
---@param state Database.EditState
---@return Database.Scan|nil
---@return string|nil err
function M.scan(buf, state)
	local result = state.result
	local ncols = #result.columns
	local overrides = state.overrides or {}
	local views = result.views or {}
	local masked = result.masked or {}
	local scan = { dirty = {}, deleted = {}, added = {} }
	local seen = {}

	local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
	for index, text in ipairs(lines) do
		local id, content = parser.split_id(text)

		if id == 0 then
			-- the header
		elseif id and result.rows[id] and not seen[id] then
			seen[id] = true
			if vim.trim(content) == "" then
				return nil, ("row %d is empty: delete its line (dd) to delete the row"):format(id)
			end

			local texts, anchored = row_texts(buf, state, id, index - 1, content)
			if not texts then
				return nil, ("row %d %s"):format(id, anchored)
			end

			for col_idx = 1, ncols do
				local original = result.rows[id][col_idx]
				-- what the cell showed: the value, or its placeholder / its start (`parser.mask`)
				local shown = parser.grid_text(result, id, col_idx)
				local text = texts[col_idx]
				local override = overrides[id] and overrides[id][col_idx]

				local value
				if override ~= nil and vim.trim(text) == vim.trim((parser.cell_text(override, views[col_idx]))) then
					-- edited in the cell float: the grid shows it on one line (masked like the
					-- rest), the value is whole
					value = override
				elseif anchored and text ~= shown or not anchored and vim.trim(text) ~= vim.trim(shown) then
					if masked[id] and masked[id][col_idx] then
						-- the grid never had the value: what was typed would replace all of it
						return nil,
							("%q of row %d is not shown whole in the grid (result.max_width / placeholders): edit it in the cell float"):format(
								result.columns[col_idx],
								id
							)
					end
					value = M.parse_cell(text)
				end

				if value ~= nil and value ~= original then
					table.insert(scan.dirty, { row = id, column = col_idx, value = value })
				end
			end
		elseif vim.trim(content) ~= "" then
			local values, err = M.parse_new_row(content, ncols)
			if not values then
				return nil, ("new line %d %s"):format(index, err)
			end
			table.insert(scan.added, { line = index, values = values })
		end
	end

	for row_idx = 1, #result.rows do
		if not seen[row_idx] then
			table.insert(scan.deleted, row_idx)
		end
	end

	return scan, nil
end

--- Which cells no longer match what was rendered.
---@param buf number
---@return Database.DirtyCell[]
function M.dirty_cells(buf)
	local state = states[buf]
	if not state or not state.editable then
		return {}
	end
	local scan = M.scan(buf, state)
	return scan and scan.dirty or {}
end

--- The cell under a position of the grid, from the anchors.
---@param buf number
---@param line number 0-based
---@param col number 0-based byte column
---@return {row: number, column: number, from: number, to: number}|nil
function M.cell_at(buf, line, col)
	local state = states[buf]
	if not (state and state.anchors) then
		return nil
	end
	local text = vim.api.nvim_buf_get_lines(buf, line, line + 1, false)[1] or ""
	local id = parser.split_id(text)
	local row = id and state.anchors[id]
	if not row then
		return nil
	end

	-- the last cell starting at or before the cursor: a cell runs from the space before
	-- its value to the separator after its padding
	local best
	for col_idx, mark_id in pairs(row) do
		local mark = vim.api.nvim_buf_get_extmark_by_id(buf, NS_CELL, mark_id, { details = true })
		if mark and mark[1] == line and mark[3] and mark[3].end_row == line then
			if mark[2] - 1 <= col and (not best or mark[2] > best.from) then
				best = { row = id, column = col_idx, from = mark[2], to = mark[3].end_col }
			end
		end
	end
	return best
end

--- Every cell of a row's line, from the anchors (they follow the edits): nil unless all
--- of them are still on that line.
---@param buf number
---@param line number 0-based
---@return {from: number, to: number}[]|nil
function M.row_cells(buf, line)
	local state = states[buf]
	if not (state and state.anchors) then
		return nil
	end
	local text = vim.api.nvim_buf_get_lines(buf, line, line + 1, false)[1] or ""
	local id = parser.split_id(text)
	local row = id and state.anchors[id]
	if not row then
		return nil
	end
	local cells = {}
	for col_idx = 1, #state.result.columns do
		local mark = row[col_idx] and vim.api.nvim_buf_get_extmark_by_id(buf, NS_CELL, row[col_idx], { details = true })
		if not (mark and mark[1] == line and mark[3] and mark[3].end_row == line) then
			return nil
		end
		cells[col_idx] = { from = mark[2], to = mark[3].end_col }
	end
	return cells
end

--- Replace a cell's text in the grid with `value`, keeping the whole value (several
--- lines, say) for the write: the grid can only show it on one line.
---@param buf number
---@param cell {row: number, column: number, from: number, to: number}
---@param line number 0-based
---@param value string|userdata
function M.set_cell(buf, cell, line, value)
	local state = states[buf]
	if not state then
		return
	end
	-- shown like the column's other cells: cut, or as its placeholder
	local shown = parser.cell_text(value, (state.result.views or {})[cell.column])
	vim.api.nvim_buf_set_text(buf, line, cell.from, line, cell.to, { shown })
	state.overrides = state.overrides or {}
	state.overrides[cell.row] = state.overrides[cell.row] or {}
	state.overrides[cell.row][cell.column] = value
end

--- Turn dirty cells into one UPDATE per row.
---
--- Each statement comes twice: as SQL text with its values inline, which is
--- what the user is shown and what the history keeps, and as the same
--- statement with placeholders and its values apart, which is what runs.
---@param buf number
---@return string[] statements
---@return string|nil err
---@return Database.Statement[] prepared same order as `statements`
function M.statements(buf)
	local state = states[buf]
	if not state or not state.editable then
		return {}, state and state.reason or "result is not editable", {}
	end

	local scan, scan_err = M.scan(buf, state)
	if not scan then
		return {}, scan_err, {}
	end
	local dirty, deleted, added = scan.dirty, scan.deleted, scan.added

	if #dirty == 0 and #deleted == 0 and #added == 0 then
		return {}, nil, {}
	end

	-- Without the key there is no saying which row a changed or removed line
	-- was: only new rows can go in.
	if state.insert_only and (#dirty > 0 or #deleted > 0) then
		return {}, state.insert_only .. ": rows can only be added here (select it to change or delete rows)", {}
	end

	-- A value the engine shortened is not on screen in full: writing the cell
	-- back would replace the whole value with the part that was shown.
	local cut = state.result.cut or {}
	for _, cell in ipairs(dirty) do
		if cut[cell.row] and cut[cell.row][cell.column] then
			return {},
				("%q of row %d is too long to be shown whole, so it cannot be edited here"):format(
					state.result.columns[cell.column],
					cell.row
				),
				{}
		end
	end

	local column_index = {}
	for idx, name in ipairs(state.result.columns) do
		column_index[name:lower()] = idx
	end

	-- Grouped per row: fewer round trips, and a row edited across three columns
	-- is one logical change.
	local by_row = {}
	local order = {}

	for _, cell in ipairs(dirty) do
		if not by_row[cell.row] then
			by_row[cell.row] = {}
			table.insert(order, cell.row)
		end
		table.insert(by_row[cell.row], cell)
	end

	local statements = {}
	local prepared = {}

	---@param row_idx number
	---@return {column: string, value: any}[]|nil, string|nil
	local function key_predicates(row_idx)
		local wheres = {}

		for _, key in ipairs(state.keys) do
			local idx = column_index[key:lower()]
			if not idx then
				return nil, ("primary key %q is not in the result"):format(key)
			end

			-- From the ORIGINAL values, never the edited buffer: the user may have
			-- edited the key column itself, and the row to find is the one
			-- identified by its old value.
			table.insert(wheres, { column = key, value = state.result.rows[row_idx][idx] })
		end

		return wheres, nil
	end

	for _, row_idx in ipairs(deleted) do
		local wheres, err = key_predicates(row_idx)
		if not wheres then
			return {}, err, {}
		end

		local spec = { table_name = state.table_name, schema = state.schema, wheres = wheres }
		table.insert(statements, dialect.delete(spec, state.db_type))
		table.insert(prepared, dialect.prepare("delete", spec, state.db_type))
	end

	for _, row_idx in ipairs(order) do
		local sets = {}
		for _, cell in ipairs(by_row[row_idx]) do
			table.insert(sets, { column = state.result.columns[cell.column], value = cell.value })
		end

		local wheres, err = key_predicates(row_idx)
		if not wheres then
			return {}, err, {}
		end

		local spec = { table_name = state.table_name, schema = state.schema, sets = sets, wheres = wheres }
		table.insert(statements, dialect.update(spec, state.db_type))
		table.insert(prepared, dialect.prepare("update", spec, state.db_type))
	end

	-- New rows last: a key freed by a DELETE above may be reused below. An
	-- empty cell is left to the column's default (an auto-increment key, a
	-- `DEFAULT now()`); `NULL` is NULL.
	for _, row in ipairs(added) do
		local sets = {}
		for col_idx, value in ipairs(row.values) do
			if value ~= "" then
				table.insert(sets, { column = state.result.columns[col_idx], value = value })
			end
		end

		local spec = { table_name = state.table_name, schema = state.schema, sets = sets }
		table.insert(statements, dialect.insert(spec, state.db_type))
		table.insert(prepared, dialect.prepare("insert", spec, state.db_type))
	end

	return statements, nil, prepared
end

--- Write the statements: all of them, each changing exactly one row, or
--- nothing. The engine does it in one transaction (a savepoint when the user
--- already has one open) and counts the rows itself.
---@param buf number
---@param prepared Database.Statement[]
---@param callback fun(ok: boolean, err: string|nil)
function M.apply(buf, prepared, callback)
	local state = states[buf]
	if not state then
		callback(false, "no edit state")
		return
	end

	executor.apply(state.url, prepared, function(ok, err)
		if not ok then
			local first = vim.split(vim.trim(tostring(err)), "\n")[1]

			if first:match("rows instead of") then
				callback(
					false,
					"the row was not matched exactly once -- it may have changed or been deleted. "
						.. "Nothing was written; re-run the query."
				)
				return
			end

			callback(false, first)
			return
		end

		callback(true, nil)
	end)
end

return M
