local parser = require("database.utils.parser")

-- What a cell shows in the grid (`result.max_width`, `result.placeholders`): widths,
-- rendering and editing all read it, so it must be one function's answer.
describe("cell masking", function()
	describe("shorten", function()
		it("keeps a text that fits", function()
			assert.are.equal("abc", parser.shorten("abc", 3))
		end)

		it("cuts to the width, the ellipsis included", function()
			local text = parser.shorten("abcdefgh", 5)
			assert.are.equal("abcd" .. parser.ELLIPSIS, text)
			assert.are.equal(5, vim.fn.strdisplaywidth(text))
		end)

		it("counts display cells, not bytes", function()
			local text = parser.shorten("日本語テキスト", 5)
			assert.is_true(vim.fn.strdisplaywidth(text) <= 5)
			assert.are.equal(parser.ELLIPSIS, text:sub(-#parser.ELLIPSIS))
		end)
	end)

	describe("cell_text", function()
		it("shows the value without a view", function()
			assert.are.same({ "ada", nil }, { parser.cell_text("ada") })
		end)

		it("cuts a long value and says so", function()
			local text, masked = parser.cell_text("abcdefgh", { max_width = 4 })
			assert.are.equal("abc" .. parser.ELLIPSIS, text)
			assert.are.equal("short", masked)
		end)

		it("replaces a value over the width with the placeholder", function()
			local text, masked = parser.cell_text('{"a": 1, "b": 2}', { max_width = 8, placeholder = "{ ... }" })
			assert.are.equal("{ ... }", text)
			assert.are.equal("placeholder", masked)
		end)

		it("shows a value that fits, placeholder or not", function()
			assert.are.same({ '{"a": 1}', nil }, { parser.cell_text('{"a": 1}', { max_width = 8, placeholder = "x" }) })
		end)

		it("never uses the placeholder without a width", function()
			assert.are.same({ '{"a": 1}', nil }, { parser.cell_text('{"a": 1}', { placeholder = "x" }) })
		end)

		it("always shows NULL as NULL", function()
			assert.are.same({ "NULL", nil }, { parser.cell_text(vim.NIL, { placeholder = "x", max_width = 1 }) })
		end)
	end)

	describe("column_views", function()
		local result = {
			columns = { "id", "Password", "payload", "data" },
			types = { "int4", "text", "JSONB", "bytea" },
			classes = { "number", "string", "json", "binary" },
			rows = {},
		}

		it("takes the width for every column", function()
			local views = parser.column_views(result, { max_width = 50 })
			for _, view in ipairs(views) do
				assert.are.equal(50, view.max_width)
			end
		end)

		it("hides the columns listed by name, case-insensitively", function()
			local views = parser.column_views(result, { placeholders = { name = { "password" } } })
			assert.are.equal(parser.HIDDEN, views[2].placeholder)
			assert.is_nil(views[1].placeholder)
		end)

		it("takes a name -> text map", function()
			local views = parser.column_views(result, { placeholders = { name = { id = "#" } } })
			assert.are.equal("#", views[1].placeholder)
		end)

		it("matches a kind or a type name", function()
			local views = parser.column_views(result, { placeholders = { ft = { json = "{ ... }", bytea = "<bin>" } } })
			assert.are.equal("{ ... }", views[3].placeholder)
			assert.are.equal("<bin>", views[4].placeholder)
		end)

		it("prefers the name over the kind", function()
			local views =
				parser.column_views(result, { placeholders = { name = { payload = "p" }, ft = { json = "j" } } })
			assert.are.equal("p", views[3].placeholder)
		end)
	end)

	describe("mask", function()
		it("lays out the header and cells, and the widths follow", function()
			local result = {
				columns = { "id", "a_long_header" },
				classes = { "number", "json" },
				types = { "int4", "jsonb" },
				rows = { { "1", '{"key": "value"}' }, { "2", vim.NIL } },
			}
			parser.mask(
				result,
				parser.column_views(result, { max_width = 6, placeholders = { ft = { json = "{…}" } } })
			)

			assert.are.equal("a_lon" .. parser.ELLIPSIS, result.shown[0][2])
			assert.are.equal("{…}", result.shown[1][2])
			assert.are.equal("placeholder", result.masked[1][2])
			assert.are.equal("NULL", result.shown[2][2])
			assert.is_nil(result.masked[2][2])
			assert.are.same({ 2, 6 }, parser.calculate_column_widths(result))
			assert.are.equal("{…}", parser.grid_text(result, 1, 2))
		end)
	end)
end)
