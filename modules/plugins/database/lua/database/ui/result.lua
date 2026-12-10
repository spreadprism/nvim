local parser = require("database.utils.parser")
local config = require("database.config")
local icons = require("database.ui.icons")
local sticky = require("database.ui.sticky")
local rowid = require("database.ui.rowid")

local M = {}

local workbench

function M.setup(workbench_ref)
	workbench = workbench_ref
end

-- Result state lives on the workbench instance so two workbenches keep their
-- own last result; these names are proxied for the modules that read them.
local RESULT_FIELDS = {
	last_result = true,
	last_table = true,
	last_query = true,
	last_duration = true,
	last_conn_name = true,
	last_timestamp = true,
	last_result_width = true,
	-- the grid as rendered, by row id (0: the header): `lines[id]`, `spans[id]` (byte
	-- offsets of each cell's text on its line, hidden id included)
	last_grid = true,
	run = true,
}

---@class Database.RunView one statement's result, as the pane holds it
---@field index integer 0-based position in the run (the engine's index)
---@field statement string
---@field has_rows boolean
---@field columns table[] engine columns (name, type, class)
---@field rows any[][] the rows of the page shown
---@field cut integer[][] cells of the page that were cut
---@field offset integer 0-based first row of the page shown
---@field stored integer rows the engine kept
---@field total integer rows the statement returned
---@field truncated boolean rows beyond `max_rows` were dropped
---@field affected integer rows changed, -1 when unknown
---@field error string|nil
---@field notices string[]
---@field elapsed number ms

---@class Database.Run what the result pane shows: the results of one execution
---@field url string
---@field conn_name string|nil
---@field text string what was run
---@field views Database.RunView[]
---@field shown integer index into `views` of the result on screen (0: none yet)
---@field running boolean
---@field started integer epoch seconds
---@field tx string|nil transaction state once done
---@field reconnected boolean|nil the connection was lost and reopened for this run

setmetatable(M, {
	__index = function(_, k)
		if RESULT_FIELDS[k] then
			return workbench._state().result[k]
		end
	end,
	__newindex = function(t, k, v)
		if RESULT_FIELDS[k] then
			workbench._state().result[k] = v
			return
		end
		rawset(t, k, v)
	end,
})

---@param result Database.QueryResult
---@param widths number[]
---@return string[] lines
---@return boolean has_header
---@return {from: number, to: number}[][] spans Per line, per column, in bytes
local function render_result_lines(result, widths)
	local lines = {}
	local spans = {}
	local has_header = #result.columns > 0
	-- every line, the header too, gets a hidden id of the same width (`parser.id_prefix`):
	-- the same number of hidden bytes on each line keeps the columns aligned when the
	-- window scrolls sideways
	local digits = #tostring(math.max(#result.rows, 1))

	---@param id integer
	---@param cells any[] what the cells show (`parser.mask`), or their values
	local function add(id, cells)
		local prefix = parser.id_prefix(id, digits)
		local line, cell_spans = parser.render_row(cells, widths)
		for _, span in ipairs(cell_spans) do
			span.from = span.from + #prefix
			span.to = span.to + #prefix
		end
		table.insert(lines, prefix .. line)
		table.insert(spans, cell_spans)
	end

	local shown = result.shown or {}
	if has_header then
		add(0, shown[0] or result.columns)
	end

	for index, row in ipairs(result.rows) do
		add(index, shown[index] or row)
	end

	return lines, has_header, spans
end

--- Highlight of each kind of column, as the engine classifies its type.
local CLASS_HL = {
	number = "DatabaseNumber",
	string = "DatabaseString",
	boolean = "DatabaseBoolean",
	datetime = "DatabaseDateTime",
	uuid = "DatabaseUuid",
	json = "DatabaseJson",
	binary = "DatabaseBinary",
}

---@param cell string
---@param class? string the column's kind; without one the text is sniffed
---@return string
local function detect_cell_hl(cell, class)
	-- Only a real null is DatabaseNull: the four-character string 'NULL' is a
	-- distinct value, and it must not look like one.
	if cell == nil or cell == vim.NIL then
		return "DatabaseNull"
	end

	if class and CLASS_HL[class] then
		return CLASS_HL[class]
	end

	if type(cell) ~= "string" then
		cell = tostring(cell)
	end

	if cell == "" then
		return "DatabaseString"
	elseif cell:match("^%-?%d+%.?%d*$") then
		return "DatabaseNumber"
	elseif cell:match("^[Tt]rue$") or cell:match("^[Ff]alse$") or cell == "t" or cell == "f" then
		return "DatabaseBoolean"
	elseif cell:match("^%d%d%d%d%-%d%d%-%d%d") then
		return "DatabaseDateTime"
	elseif cell:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$") then
		return "DatabaseUuid"
	elseif cell:match("^[%[{]") then
		return "DatabaseJson"
	else
		return "DatabaseString"
	end
end

-- the json grammar's highlights query (nil: no json parser, or not loaded yet)
local json_query

--- Highlight a json cell the way a json buffer is: its text is parsed with the json
--- grammar and every capture is put on the cell as `@<capture>.json`. A cut value or a
--- placeholder parses partly, which is enough to colour what is there.
---@param bufnr integer
---@param ns integer
---@param line integer 0-based
---@param from integer byte column of the cell's text
---@param text string what the cell shows
---@return boolean done false without a json parser
local function highlight_json(bufnr, ns, line, from, text)
	if json_query == nil then
		local ok, query = pcall(vim.treesitter.query.get, "json", "highlights")
		json_query = ok and query or false
	end
	if not json_query then
		return false
	end
	local ok, ts_parser = pcall(vim.treesitter.get_string_parser, text, "json")
	if not ok or not ts_parser then
		return false
	end
	local tree = ts_parser:parse()[1]
	if not tree then
		return false
	end
	for id, node in json_query:iter_captures(tree:root(), text, 0, -1) do
		local name = json_query.captures[id]
		-- `_name` captures are helpers of the query, not colours
		if name:sub(1, 1) ~= "_" then
			local _, start_col, _, end_col = node:range()
			pcall(vim.api.nvim_buf_set_extmark, bufnr, ns, line, from + start_col, {
				end_col = from + end_col,
				hl_group = "@" .. name .. ".json",
				-- over the zebra rows, and a nested capture over its parent's
				priority = 4200 + start_col,
			})
		end
	end
	return true
end

---@param bufnr number
---@param result Database.QueryResult
---@param widths number[]
---@param has_header boolean
---@param spans {from: number, to: number}[][] Recorded at render time
local function apply_highlights(bufnr, result, widths, has_header, spans)
	local ns = vim.api.nvim_create_namespace("database_result")
	vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)

	local header_offset = has_header and 1 or 0
	local total_lines = #result.rows + header_offset

	if has_header then
		vim.api.nvim_buf_set_extmark(bufnr, ns, 0, 0, { end_row = 1, hl_group = "DatabaseHeader" })
	end

	for line_num = header_offset, total_lines - 1 do
		local row_idx = line_num - header_offset + 1
		local row_hl = row_idx % 2 == 1 and "DatabaseRowOdd" or "DatabaseRowEven"
		vim.api.nvim_buf_set_extmark(bufnr, ns, line_num, 0, { end_row = line_num + 1, hl_group = row_hl })
	end

	-- Dim the separators. Their offsets are known from the spans, so the line is
	-- never re-parsed -- a value may itself contain a pipe, which is exactly why
	-- splitting the rendered text is forbidden.
	for line_num = 0, #spans - 1 do
		local line_spans = spans[line_num + 1]
		for col_idx = 1, #line_spans - 1 do
			local sep = line_spans[col_idx + 1].from - 1 - #parser.SEPARATOR
			vim.api.nvim_buf_set_extmark(bufnr, ns, line_num, sep, {
				end_col = sep + #parser.SEPARATOR,
				hl_group = "DatabaseSeparator",
			})
		end
	end

	for row_idx, row in ipairs(result.rows) do
		local line_num = row_idx - 1 + header_offset
		local row_spans = spans[line_num + 1] or {}

		for col_idx, cell in ipairs(row) do
			local span = row_spans[col_idx]
			local class = result.classes and result.classes[col_idx]
			local is_cut = result.cut and result.cut[row_idx] and result.cut[row_idx][col_idx]
			if
				span
				and class == "json"
				and not is_cut
				and cell ~= nil
				and cell ~= vim.NIL
				and highlight_json(bufnr, ns, line_num, span.from, parser.grid_text(result, row_idx, col_idx))
			then
				span = nil
			end
			if span then
				local hl = detect_cell_hl(cell, class)
				-- a value the engine shortened is not the value: it must not pass for it
				-- (a placeholder keeps its column's colour: `{ ... }` of a json column is json)
				if result.cut and result.cut[row_idx] and result.cut[row_idx][col_idx] then
					hl = "DatabaseCut"
				end
				vim.api.nvim_buf_set_extmark(bufnr, ns, line_num, span.from, {
					end_col = span.to,
					hl_group = hl,
				})
			end
		end
	end
end

---@param raw string
---@return string[] lines, table[] highlights
local function format_error(raw)
	local lines = {}
	local highlights = {}

	table.insert(lines, "")
	table.insert(lines, " ✗ Query Error")
	table.insert(highlights, { line = 1, hl = "ErrorMsg", col_start = 0, col_end = -1 })
	table.insert(lines, "")

	local raw_lines = vim.split(raw, "\n")
	local found_content = false

	for _, line in ipairs(raw_lines) do
		if line ~= "" then
			if line:match("^ERROR:") then
				local msg = line:match("^ERROR:%s*(.+)") or line
				table.insert(lines, "   " .. msg)
				table.insert(highlights, { line = #lines - 1, hl = "Normal", col_start = 0, col_end = -1 })
				found_content = true
			elseif line:match("^LINE %d+:") then
				table.insert(lines, "")
				table.insert(lines, "   → " .. line)
				table.insert(highlights, { line = #lines - 1, hl = "WarningMsg", col_start = 0, col_end = -1 })
				found_content = true
			elseif line:match("^%s*%^%s*$") then
				table.insert(lines, "     " .. line)
				table.insert(highlights, { line = #lines - 1, hl = "Comment", col_start = 0, col_end = -1 })
				found_content = true
			elseif found_content then
				table.insert(lines, "   " .. line)
				table.insert(highlights, { line = #lines - 1, hl = "Comment", col_start = 0, col_end = -1 })
			end
		end
	end

	if not found_content then
		for _, line in ipairs(raw_lines) do
			if line ~= "" then
				table.insert(lines, "   " .. line)
				table.insert(highlights, { line = #lines - 1, hl = "Normal", col_start = 0, col_end = -1 })
			end
		end
	end

	table.insert(lines, "")

	return lines, highlights
end

--- The verb a statement opens with, past any comment: what a statement
--- without rows is reported by.
---@param statement string
---@return string
local function statement_verb(statement)
	local text = statement
	local previous
	repeat
		previous = text
		text = text:gsub("^%s+", ""):gsub("^%-%-[^\n]*\n?", ""):gsub("^#[^\n]*\n?", ""):gsub("^/%*.-%*/", "")
	until text == previous
	return (text:match("^(%a+)") or "statement"):upper()
end

---@param verb string
---@param count number|nil
---@return string[] lines, table[] highlights
local function format_mutation_result(verb, count)
	local lines = {}
	local highlights = {}

	local verb_config = {
		UPDATE = { icon = icons.mut_update, hl = "DatabaseHistoryUpdate", label = "updated" },
		DELETE = { icon = icons.mut_delete, hl = "DatabaseHistoryDelete", label = "deleted" },
		INSERT = { icon = icons.mut_insert, hl = "DatabaseHistoryInsert", label = "inserted" },
		CREATE = { icon = icons.mut_create, hl = "DatabaseHistoryCreate", label = "created" },
		DROP = { icon = icons.mut_delete, hl = "DatabaseHistoryDelete", label = "dropped" },
		ALTER = { icon = icons.mut_update, hl = "DatabaseHistoryAlter", label = "altered" },
		TRUNCATE = { icon = icons.mut_delete, hl = "DatabaseHistoryTruncate", label = "truncated" },
	}

	local cfg = verb_config[verb] or { icon = "✓", hl = "String", label = "completed" }

	table.insert(lines, "")

	local result_line
	if count then
		local row_word = count == 1 and "row" or "rows"
		result_line = string.format(" %s %d %s %s", cfg.icon, count, row_word, cfg.label)
	else
		result_line = string.format(" %s %s successful", cfg.icon, verb)
	end
	table.insert(lines, result_line)
	table.insert(highlights, { line = 1, hl = cfg.hl, col_start = 0, col_end = -1 })

	table.insert(lines, "")

	return lines, highlights
end

---@param lines string[]
---@param highlights table[]
local function show_message(lines, highlights)
	vim.api.nvim_buf_set_lines(workbench.result_buf, 0, -1, false, lines)
	vim.bo[workbench.result_buf].modifiable = false
	vim.bo[workbench.result_buf].modified = false

	if workbench.result_win and vim.api.nvim_win_is_valid(workbench.result_win) then
		vim.wo[workbench.result_win].number = false
		vim.wo[workbench.result_win].relativenumber = false
	end

	local ns = vim.api.nvim_create_namespace("database_result")
	vim.api.nvim_buf_clear_namespace(workbench.result_buf, ns, 0, -1)
	for _, hl in ipairs(highlights) do
		vim.api.nvim_buf_set_extmark(
			workbench.result_buf,
			ns,
			hl.line,
			hl.col_start,
			{ end_row = hl.line + 1, end_col = 0, hl_group = hl.hl }
		)
	end
end

--- Whether the pane is the current window of the current tabpage's workbench:
--- only then may a finished query move the cursor or the focus.
---@return boolean
local function on_screen()
	return workbench.result_win ~= nil
		and vim.api.nvim_win_is_valid(workbench.result_win)
		and vim.api.nvim_win_get_tabpage(workbench.result_win) == vim.api.nvim_get_current_tabpage()
end

--- Draw one result of the run: an error, a count of changed rows, or rows.
---@param view Database.RunView
---@param quiet? boolean no notification (paging, not a fresh result)
local function render(view, quiet)
	if not workbench.result_buf or not vim.api.nvim_buf_is_valid(workbench.result_buf) then
		return
	end

	local editable = require("database.ui.editable")
	local elapsed = view.elapsed or 0

	vim.bo[workbench.result_buf].modifiable = true

	-- Cleared up front: every branch below that is not a table grid has no
	-- header line for the float to stand in for.
	sticky.set_header(workbench._state(), nil)
	-- only the table style has row ids; it turns them back on below
	rowid.conceal(workbench.result_win, false)
	rowid.detach(workbench.result_buf)
	require("database.ui.cell").close(true)
	pcall(vim.treesitter.stop, workbench.result_buf)
	vim.bo[workbench.result_buf].filetype = "database_result"

	M.last_query = view.statement
	M.last_duration = elapsed
	M.last_grid = nil

	if view.error and view.error ~= "" then
		editable.detach(workbench.result_buf)
		vim.bo[workbench.result_buf].buftype = "nofile"
		local lines, highlights = format_error(view.error)
		show_message(lines, highlights)
		M.last_result = { columns = {}, rows = {}, row_count = 0, raw = view.error }
		M.last_table = nil
		require("database.ui.winbar").refresh_result()
		if not quiet then
			vim.notify("[database] Query error", vim.log.levels.ERROR)
		end
		return
	end

	if not view.has_rows then
		editable.detach(workbench.result_buf)
		vim.bo[workbench.result_buf].buftype = "nofile"
		local verb = statement_verb(view.statement)
		local count = view.affected >= 0 and view.affected or nil
		-- a count only says something for the statements that change rows
		if verb ~= "UPDATE" and verb ~= "DELETE" and verb ~= "INSERT" and verb ~= "REPLACE" and verb ~= "MERGE" then
			count = nil
		end
		local lines, highlights = format_mutation_result(verb, count)
		for _, notice in ipairs(view.notices or {}) do
			table.insert(lines, "   " .. notice)
			table.insert(highlights, { line = #lines - 1, hl = "Comment", col_start = 0, col_end = -1 })
		end
		show_message(lines, highlights)

		M.last_result = { columns = {}, rows = {}, row_count = count or 0, raw = "" }
		M.last_table = nil
		require("database.ui.winbar").refresh_result()

		if not quiet then
			local status_msg = count and string.format(" %s: %d rows (%.1fms) ", verb, count, elapsed)
				or string.format(" %s successful (%.1fms) ", verb, elapsed)
			vim.notify(status_msg, vim.log.levels.INFO)
		end
		return
	end

	local cfg = config.get()

	if workbench.result_win and vim.api.nvim_win_is_valid(workbench.result_win) then
		vim.wo[workbench.result_win].number = cfg.result.show_line_number
	end

	local result_style = cfg.result.style or "table"
	local table_result = parser.from_engine(view)
	local result = parser.style(table_result, result_style)
	M.last_table = table_result
	M.last_result = result

	if #table_result.rows == 0 then
		editable.detach(workbench.result_buf)
		vim.bo[workbench.result_buf].buftype = "nofile"
		vim.api.nvim_buf_set_lines(workbench.result_buf, 0, -1, false, { "No results returned" })
		vim.api.nvim_buf_clear_namespace(workbench.result_buf, vim.api.nvim_create_namespace("database_result"), 0, -1)
		vim.bo[workbench.result_buf].modifiable = false
		vim.bo[workbench.result_buf].modified = false
		require("database.ui.winbar").refresh_result()
		return
	end

	if result_style ~= "table" then
		editable.detach(workbench.result_buf)
		vim.bo[workbench.result_buf].buftype = "nofile"
		local ns = vim.api.nvim_create_namespace("database_result")
		vim.api.nvim_buf_clear_namespace(workbench.result_buf, ns, 0, -1)
	end

	if result_style == "raw" then
		local raw_lines = vim.split(result.raw, "\n")
		vim.api.nvim_buf_set_lines(workbench.result_buf, 0, -1, false, raw_lines)
		vim.bo[workbench.result_buf].modifiable = false
		require("database.ui.winbar").refresh_result()
		return
	end

	if result_style == "json" then
		local json_lines = vim.split(result.raw, "\n")
		vim.api.nvim_buf_set_lines(workbench.result_buf, 0, -1, false, json_lines)
		vim.bo[workbench.result_buf].modifiable = false
		local ok = pcall(vim.treesitter.start, workbench.result_buf, "json")
		if not ok then
			vim.bo[workbench.result_buf].filetype = "json"
		end
		require("database.ui.winbar").refresh_result()
		return
	end

	if result_style == "vertical" then
		local vert_lines = vim.split(result.raw, "\n")
		vim.api.nvim_buf_set_lines(workbench.result_buf, 0, -1, false, vert_lines)
		vim.bo[workbench.result_buf].modifiable = false

		local ns = vim.api.nvim_create_namespace("database_result")
		local class_of = {}
		for i, col in ipairs(table_result.columns) do
			class_of[col] = table_result.classes[i]
		end

		for i, line in ipairs(vert_lines) do
			local ln = i - 1
			if line:match("^%-%[ RECORD %d+") then
				vim.api.nvim_buf_set_extmark(
					workbench.result_buf,
					ns,
					ln,
					0,
					{ end_row = ln + 1, hl_group = "DatabaseHeader" }
				)
			else
				local sep = line:find(" | ", 1, true)
				if sep then
					local col_name = vim.trim(line:sub(1, sep - 1))
					local col_start = line:find(col_name, 1, true)
					vim.api.nvim_buf_set_extmark(
						workbench.result_buf,
						ns,
						ln,
						col_start - 1,
						{ end_col = col_start - 1 + #col_name, hl_group = "DatabaseKey" }
					)

					vim.api.nvim_buf_set_extmark(
						workbench.result_buf,
						ns,
						ln,
						sep - 1,
						{ end_col = sep + 2, hl_group = "DatabaseBorder" }
					)

					local value = line:sub(sep + 3)
					local value_start = sep + 2
					-- the rendered NULL is the only thing the text can say about a null
					local hl_group = value == "NULL" and "DatabaseNull" or detect_cell_hl(value, class_of[col_name])
					vim.api.nvim_buf_set_extmark(
						workbench.result_buf,
						ns,
						ln,
						value_start,
						{ end_col = value_start + #value, hl_group = hl_group }
					)
				end
			end
		end

		require("database.ui.winbar").refresh_result()
		return
	end

	if result_style == "markdown" then
		local md_lines = vim.split(result.raw, "\n")
		vim.api.nvim_buf_set_lines(workbench.result_buf, 0, -1, false, md_lines)
		vim.bo[workbench.result_buf].modifiable = false
		local ok = pcall(vim.treesitter.start, workbench.result_buf, "markdown")
		if not ok then
			vim.bo[workbench.result_buf].filetype = "markdown"
		end
		require("database.ui.winbar").refresh_result()
		return
	end

	-- what each cell shows: cut to `max_width`, or a placeholder (`result.placeholders`)
	parser.mask(result, parser.column_views(result, cfg.result))
	local widths = parser.calculate_column_widths(result)
	local lines, has_header, spans = render_result_lines(result, widths)

	local grid = { lines = {}, spans = {} }
	for index, line in ipairs(lines) do
		local id = parser.split_id(line)
		if id then
			grid.lines[id], grid.spans[id] = line, spans[index]
		end
	end
	M.last_grid = grid

	local grid_width = 0
	for _, w in ipairs(widths) do
		grid_width = grid_width + w + 2 + #parser.SEPARATOR
	end
	-- No trailing separator after the last column.
	M.last_result_width = math.max(grid_width - #parser.SEPARATOR, 0)

	vim.api.nvim_buf_set_lines(workbench.result_buf, 0, -1, false, lines)
	vim.bo[workbench.result_buf].modifiable = false
	rowid.conceal(workbench.result_win, true)
	rowid.attach(workbench.result_buf)

	apply_highlights(workbench.result_buf, result, widths, has_header, spans)

	-- Editing is earned by the query: a projection with a join or an aggregate
	-- has no single row to write back to.
	M.setup_editing(workbench.result_buf, result, spans, has_header and 1 or 0)

	-- A new result changes the header text, and the float is not otherwise told.
	sticky.set_header(workbench._state(), has_header and lines[1] or nil)

	require("database.ui.winbar").refresh_result()

	if not quiet then
		local status = string.format(" Result: %d rows (%.1fms) ", view.total, elapsed)
		vim.notify(status, vim.log.levels.INFO)
	end

	if workbench.result_win and vim.api.nvim_win_is_valid(workbench.result_win) then
		-- Cursor is placed on the first data row either way; focus only follows
		-- it when the user asked for that.
		local _, _, hidden = parser.split_id(lines[2] or "")
		pcall(vim.api.nvim_win_set_cursor, workbench.result_win, { 2, hidden })

		if cfg.result.focus_on_execute and not quiet and on_screen() then
			vim.api.nvim_set_current_win(workbench.result_win)
			vim.cmd("stopinsert")
		end

		sticky.follow(workbench._state(), workbench.result_win)
	end
end

-- ============================================
-- Runs: the results of one execution, and moving between them
-- ============================================

--- Start showing a new run. The previous result stays on screen until the
--- first statement answers; the winbar says a query is running.
---@param url string
---@param conn_name string|nil
---@param text string
---@return Database.Run
function M.begin_run(url, conn_name, text)
	local run = {
		url = url,
		conn_name = conn_name,
		text = text,
		views = {},
		shown = 0,
		running = true,
		started = os.time(),
	}
	M.run = run
	-- the winbar names the query being waited for
	M.last_query = M.last_query or text
	M.last_conn_name = conn_name
	M.last_timestamp = run.started
	require("database.ui.winbar").refresh_result()
	return run
end

--- A statement of the run answered: keep it, and show it.
---@param run Database.Run
---@param result table one `result` of the engine
---@return Database.RunView|nil view nil when the run is no longer the pane's
function M.add_result(run, result)
	if M.run ~= run then
		return nil
	end

	local view = {
		index = result.index or #run.views,
		statement = result.statement or run.text,
		has_rows = result.has_rows == true,
		columns = type(result.columns) == "table" and result.columns or {},
		rows = type(result.rows) == "table" and result.rows or {},
		cut = type(result.cut) == "table" and result.cut or {},
		offset = 0,
		stored = result.stored or 0,
		total = result.total or 0,
		truncated = result.truncated == true,
		affected = result.affected or -1,
		error = result.error ~= "" and result.error or nil,
		notices = type(result.notices) == "table" and result.notices or {},
		elapsed = result.elapsed_ms or 0,
	}
	table.insert(run.views, view)
	run.shown = #run.views
	-- quiet: a script of ten statements should not raise ten notifications
	render(view, true)
	return view
end

--- The run is over: report it once, and show the transaction state.
---@param run Database.Run
---@param done table|nil the engine's closing reply
---@param err string|nil the run could not be carried out at all
function M.finish_run(run, done, err)
	if M.run ~= run then
		return
	end
	run.running = false
	run.tx = done and done.tx or nil
	run.reconnected = done and done.reconnected or nil

	if err then
		-- nothing came back: the failure is the result
		local view = {
			index = #run.views,
			statement = run.text,
			has_rows = false,
			columns = {},
			rows = {},
			cut = {},
			offset = 0,
			stored = 0,
			total = 0,
			truncated = false,
			affected = -1,
			error = "ERROR: " .. tostring(err),
			notices = {},
			elapsed = 0,
		}
		table.insert(run.views, view)
		run.shown = #run.views
		render(view, false)
		return
	end

	local view = run.views[run.shown]
	if view then
		-- drawn again, this time with its notification and focus
		render(view, false)
	else
		require("database.ui.winbar").refresh_result()
	end

	if run.reconnected then
		vim.notify(
			"[database] The connection was lost and reopened: an open transaction and session settings are gone",
			vim.log.levels.WARN
		)
	end
end

--- Unsaved cell edits belong to the page they were made on: leaving it would
--- drop them without a word.
---@return boolean
local function may_leave_page()
	local buf = workbench.result_buf
	if buf and vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].modified then
		vim.notify("[database] Unsaved edits on this page: write them (:w) or undo them first", vim.log.levels.WARN)
		return false
	end
	return true
end

--- Drop the unsaved edits of the page (typed cells, cell floats / tabs set with `:w`,
--- deleted and added lines): the page is drawn again from the rows as read. The
--- database is not touched.
function M.clear_modifications()
	local run = M.run
	local view = run and run.views[run.shown]
	local buf = workbench.result_buf
	if not (view and buf and vim.api.nvim_buf_is_valid(buf)) then
		return
	end
	if not vim.bo[buf].modified then
		vim.notify("[database] No unsaved edits on this page", vim.log.levels.INFO)
		return
	end
	local win = workbench.result_win
	local cursor = win and vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_cursor(win)
	render(view, true)
	if cursor and vim.api.nvim_win_is_valid(win) then
		local last = vim.api.nvim_buf_line_count(buf)
		pcall(vim.api.nvim_win_set_cursor, win, { math.min(cursor[1], last), cursor[2] })
	end
	vim.notify("[database] Unsaved edits cleared")
end

--- Show another result of the run.
---@param delta integer
function M.step_result(delta)
	local run = M.run
	if not run or #run.views == 0 then
		return
	end
	local target = run.shown + delta
	if target < 1 or target > #run.views then
		vim.notify(("[database] Result %d of %d"):format(run.shown, #run.views), vim.log.levels.INFO)
		return
	end
	if not may_leave_page() then
		return
	end
	run.shown = target
	render(run.views[target], true)
end

--- Show another page of rows of the result on screen.
---@param delta integer in pages
function M.step_page(delta)
	local run = M.run
	local view = run and run.views[run.shown]
	if not view or not view.has_rows then
		return
	end

	local size = math.max(config.get().result.page_size, 1)
	local offset = view.offset + delta * size
	if offset < 0 or offset >= view.stored then
		local last = math.min(view.offset + size, view.stored)
		vim.notify(
			("[database] Rows %d-%d of %d%s"):format(
				view.stored == 0 and 0 or view.offset + 1,
				last,
				view.stored,
				view.truncated and "+" or ""
			),
			vim.log.levels.INFO
		)
		return
	end
	if not may_leave_page() then
		return
	end

	local wb = workbench._state()
	require("database.core.executor").rows(run.url, view.index, offset, size, function(page, err)
		workbench.with(wb, function()
			-- the pane moved on while the page was fetched
			if wb.closed or M.run ~= run or run.views[run.shown] ~= view then
				return
			end
			if err or type(page) ~= "table" then
				vim.notify("[database] " .. tostring(err or "no rows"), vim.log.levels.ERROR)
				return
			end
			view.rows = type(page.rows) == "table" and page.rows or {}
			view.cut = type(page.cut) == "table" and page.cut or {}
			view.offset = page.offset or offset
			render(view, true)
		end)
	end)
end

---@param buf number
---@param result Database.QueryResult
---@param spans {from: number, to: number}[][]
---@param header_offset number
function M.setup_editing(buf, result, spans, header_offset)
	local editable = require("database.ui.editable")
	local connection = require("database.core.connection")

	local conn_name, url = workbench.get_active_connection_context()

	if not url then
		editable.detach(buf)
		return
	end

	local state = editable.analyze(M.last_query or "", url, connection.parse_type(url), result, conn_name)
	editable.attach(buf, state, spans, header_offset)

	if state.editable then
		-- `acwrite` rather than `nofile`: `:w` is the gesture every Vim user
		-- already has for "apply this", and it makes the buffer participate in
		-- the "no write since last change" prompt, so closing the pane with
		-- unsaved cell edits warns instead of losing them.
		vim.bo[buf].buftype = "acwrite"
		vim.bo[buf].modifiable = true
		vim.bo[buf].modified = false
		M.setup_write_command(buf)
	else
		vim.bo[buf].buftype = "nofile"
		vim.bo[buf].modifiable = false
	end
end

---@param buf number
function M.setup_write_command(buf)
	local group = vim.api.nvim_create_augroup(("DatabaseWrite%d"):format(buf), { clear = true })

	vim.api.nvim_create_autocmd("BufWriteCmd", {
		group = group,
		buffer = buf,
		callback = function()
			M.commit(buf)
		end,
	})
end

--- Collect the edits, show them, and apply them only if the user agrees.
---@param buf number
function M.commit(buf)
	local editable = require("database.ui.editable")

	local statements, err, prepared = editable.statements(buf)

	if err then
		vim.notify("[database] Cannot write: " .. err, vim.log.levels.ERROR)
		return
	end

	if #statements == 0 then
		vim.bo[buf].modified = false
		vim.notify("[database] No changes to write", vim.log.levels.INFO)
		return
	end

	-- The confirmation is asynchronous and the world can move under it: the user
	-- may run another query, switch workbench, or close the pane while it is up.
	-- Everything the callback needs is captured now, and checked for staleness
	-- before a single statement runs.
	local state = editable.state(buf)
	local origin = workbench.current()

	-- The user sees exactly what will run before anything runs: a mis-escaped
	-- value becomes a visible statement rather than a silent data change.
	local lines = {}
	for _, statement in ipairs(statements) do
		vim.list_extend(lines, vim.split(statement, "\n"))
	end

	local prompt = ("Apply %d statement%s?"):format(#statements, #statements == 1 and "" or "s")

	require("database.ui.confirm").show(
		{ lines = lines, prompt = prompt, lang = "sql", count = #statements },
		function(confirmed)
			if not confirmed then
				vim.notify("[database] Write cancelled", vim.log.levels.INFO)
				return
			end

			if not vim.api.nvim_buf_is_valid(buf) or editable.state(buf) ~= state then
				-- A different result now occupies this buffer. The statements were
				-- built against the old one, so running them would write on behalf of
				-- a grid the user is no longer looking at.
				vim.notify("[database] Result changed while confirming; nothing was written", vim.log.levels.WARN)
				return
			end

			local started = vim.loop.hrtime()
			editable.apply(buf, prepared, function(ok, apply_err)
				workbench.with(origin, function()
					M.applied(buf, state, origin, statements, ok, apply_err, (vim.loop.hrtime() - started) / 1e6)
				end)
			end)
		end
	)
end

--- The write came back: report it, log it, and read the rows again.
---@param buf number
---@param state Database.EditState
---@param origin Database.Workbench|nil the workbench the write was started from
---@param statements string[] as shown in the confirmation
---@param ok boolean
---@param apply_err string|nil
---@param elapsed number ms
function M.applied(buf, state, origin, statements, ok, apply_err, elapsed)
	local editable = require("database.ui.editable")

	if not ok then
		-- The buffer stays dirty and the anchors stay put: the user's edits
		-- must not be silently discarded because the write failed.
		vim.notify("[database] Write failed: " .. tostring(apply_err), vim.log.levels.ERROR)
		return
	end

	if vim.api.nvim_buf_is_valid(buf) and editable.state(buf) == state then
		vim.bo[buf].modified = false
	end
	vim.notify(("[database] Applied %d statement%s"):format(#statements, #statements == 1 and "" or "s"))

	-- Written statements belong in the history like any other executed SQL:
	-- one entry each, so a single UPDATE can be reviewed, copied or re-run on
	-- its own. The timing is shared across the batch -- they went in one
	-- transaction -- and each touched exactly one row, or the engine would have
	-- rolled the write back.
	local history = require("database.core.history")
	local conn_name = state.conn_name or (origin and origin.conn_name) or "unknown"

	for index = #statements, 1, -1 do
		history.add({
			query = statements[index],
			timestamp = os.time(),
			conn_name = conn_name,
			duration_ms = index == 1 and elapsed or nil,
			row_count = 1,
		})
	end

	if not origin or origin.closed then
		return
	end

	if origin.history_win and vim.api.nvim_win_is_valid(origin.history_win) then
		require("database.ui.history").render()
	end

	-- Re-run the original statement: triggers, defaults and coercions mean
	-- other cells may have changed, and it rebuilds the anchors.
	if editable.state(buf) == state then
		workbench.execute_query({ query = state.query, silent = true })
	end
end

--- The row under the cursor, as an object keyed by column.
---@param row any[]
---@return string json
local function row_json(row)
	local data = M.last_table
	local fields = {}
	for i, col in ipairs(data.columns) do
		local ok, value = pcall(vim.json.encode, parser.json_value(row[i], data.classes[i]))
		fields[i] = vim.json.encode(col) .. ": " .. (ok and value or "null")
	end
	return "{" .. table.concat(fields, ", ") .. "}"
end

function M.yank_current_row()
	if not M.last_table or not workbench.result_win then
		return
	end

	-- only the grid has one line per row
	if (config.get().result.style or "table") ~= "table" then
		vim.notify("[database] Rows are yanked from the table style", vim.log.levels.WARN)
		return
	end

	-- the row is the line's id: lines move when rows are added or deleted
	local line = vim.api.nvim_get_current_line()
	if vim.api.nvim_get_current_win() ~= workbench.result_win then
		local cursor = vim.api.nvim_win_get_cursor(workbench.result_win)
		line = vim.api.nvim_buf_get_lines(workbench.result_buf, cursor[1] - 1, cursor[1], false)[1] or ""
	end
	local row_idx = parser.split_id(line)

	if not row_idx or row_idx < 1 or row_idx > #M.last_table.rows then
		vim.notify("[database] No data row selected", vim.log.levels.WARN)
		return
	end

	local json = row_json(M.last_table.rows[row_idx])
	vim.fn.setreg("+", json)
	vim.fn.setreg('"', json)
	vim.notify("[database] Row copied as JSON", vim.log.levels.INFO)
end

--- Every row of the page shown.
function M.yank_all_rows()
	if not M.last_table then
		return
	end

	local rows = {}
	for _, row in ipairs(M.last_table.rows) do
		table.insert(rows, row_json(row))
	end

	local json = "[" .. table.concat(rows, ", ") .. "]"
	vim.fn.setreg("+", json)
	vim.fn.setreg('"', json)
	vim.notify(("[database] %d rows copied as JSON"):format(#rows), vim.log.levels.INFO)
end

return M
