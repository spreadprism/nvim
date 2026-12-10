local editable = require("database.ui.editable")
local parser = require("database.utils.parser")

-- A cell the grid does not show whole (`result.max_width`, `result.placeholders`) is
-- not its value: untouched it is no edit, typed over it is refused, set from the cell
-- float it is written whole.
describe("editing a masked grid", function()
	local buf

	--- Render the way the result pane does: ids, then the masked cells.
	local function build(result, views)
		buf = vim.api.nvim_create_buf(false, true)
		parser.mask(result, views)
		local widths = parser.calculate_column_widths(result)
		local digits = #tostring(#result.rows)
		local lines, spans = {}, {}
		for id = 0, #result.rows do
			local prefix = parser.id_prefix(id, digits)
			local line, cell_spans = parser.render_row(result.shown[id], widths)
			for _, span in ipairs(cell_spans) do
				span.from, span.to = span.from + #prefix, span.to + #prefix
			end
			lines[#lines + 1] = prefix .. line
			spans[#spans + 1] = cell_spans
		end
		vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
		editable.attach(buf, {
			url = "x",
			db_type = "postgres",
			query = "SELECT id, doc FROM docs",
			editable = true,
			table_name = "docs",
			keys = { "id" },
			result = result,
		}, spans, 1)
	end

	local function docs()
		local result = {
			columns = { "id", "doc" },
			classes = { "number", "json" },
			types = { "int4", "jsonb" },
			rows = { { "1", '{"a": 1}' }, { "2", "short" } },
			row_count = 2,
			raw = "",
		}
		-- row 1's doc (8 cells) is over the width: its placeholder; row 2's (5) fits
		build(result, { {}, { max_width = 5, placeholder = "{ ... }" } })
	end

	after_each(function()
		if buf and vim.api.nvim_buf_is_valid(buf) then
			editable.detach(buf)
			vim.api.nvim_buf_delete(buf, { force = true })
		end
		buf = nil
	end)

	it("is no edit while untouched", function()
		docs()
		local statements, err = editable.statements(buf)
		assert.is_nil(err)
		assert.are.same({}, statements)
	end)

	it("refuses a value typed over a placeholder", function()
		docs()
		local line = vim.api.nvim_buf_get_lines(buf, 1, 2, false)[1]
		local from = line:find("{ ... }", 1, true) - 1
		vim.api.nvim_buf_set_text(buf, 1, from, 1, from + #"{ ... }", { "{}" })

		local statements, err = editable.statements(buf)
		assert.are.same({}, statements)
		assert.is_not_nil(err:find("not shown whole", 1, true))
	end)

	it("writes a value set from the cell float whole", function()
		docs()
		local cell = editable.cell_at(buf, 1, vim.api.nvim_buf_get_lines(buf, 1, 2, false)[1]:find("{ ... }", 1, true))
		assert.are.equal(2, cell.column)
		editable.set_cell(buf, cell, 1, '{"a": 2}')

		-- the grid still shows the placeholder
		assert.is_not_nil(vim.api.nvim_buf_get_lines(buf, 1, 2, false)[1]:find("{ ... }", 1, true))
		local statements = editable.statements(buf)
		assert.are.equal(1, #statements)
		assert.is_not_nil(statements[1]:find([[SET "doc" = '{"a": 2}']], 1, true))
	end)

	it("knows every cell of a row line", function()
		docs()
		local cells = editable.row_cells(buf, 2)
		assert.are.equal(2, #cells)
		local line = vim.api.nvim_buf_get_lines(buf, 2, 3, false)[1]
		assert.are.equal("short", line:sub(cells[2].from + 1, cells[2].to))
	end)
end)
