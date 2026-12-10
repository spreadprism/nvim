-- The workbench end to end, through the engine, on SQLite (no server needed).
local helpers = require("helpers")
local workbench = require("database.ui.workbench")
local result = require("database.ui.result")
local executor = require("database.core.executor")

describe("workbench on the engine", function()
	local wb

	before_each(function()
		helpers.setup({
			connections = { helpers.sqlite("lite") },
			layout = { { "sidebar", "editor" }, { "result", "history" } },
			result = { page_size = 3 },
			history = { persist = false },
		})
		wb = workbench.open_for("lite")
		helpers.run([[
			create table people (id integer primary key, name text, age integer);
			insert into people (name, age) values ('ada', 36), (NULL, NULL), ('', 0), ('grace', 85), ('linus', 54);
		]])
	end)

	after_each(function()
		helpers.close_all()
	end)

	it("opens a tabpage with its four panes", function()
		assert.is_truthy(wb)
		assert.is_true(vim.api.nvim_win_is_valid(wb.sidebar_win))
		assert.is_true(vim.api.nvim_win_is_valid(wb.editor_win))
		assert.is_true(vim.api.nvim_win_is_valid(wb.result_win))
		assert.is_true(vim.api.nvim_win_is_valid(wb.history_win))
	end)

	it("renders rows as a grid, NULL apart from an empty string", function()
		local run = helpers.run("select id, name, age from people order by id")
		assert.are.equal(1, #run.views)

		local lines = helpers.result_lines()
		assert.are.equal(4, #lines) -- header + a page of 3
		assert.is_truthy(lines[1]:match("id") and lines[1]:match("name") and lines[1]:match("age"))
		assert.is_truthy(lines[2]:match("ada"))
		assert.is_truthy(lines[3]:match("NULL"))
		assert.is_falsy(lines[4]:match("NULL"))
		assert.are.equal(vim.NIL, result.last_table.rows[2][2])
		assert.are.equal("", result.last_table.rows[3][2])
		assert.are.same({ "number", "string", "number" }, result.last_table.classes)
	end)

	it("pages through the rows of a result", function()
		local run = helpers.run("select id from people order by id")
		local view = run.views[1]
		assert.are.equal(5, view.stored)
		assert.are.equal(3, #view.rows)

		workbench.next_page()
		helpers.wait(function()
			return view.offset == 3
		end, "the second page")
		assert.are.same({ { "4" }, { "5" } }, view.rows)
		assert.are.equal(3, #helpers.result_lines())

		workbench.next_page() -- past the end: stays
		assert.are.equal(3, view.offset)

		workbench.prev_page()
		helpers.wait(function()
			return view.offset == 0
		end, "the first page again")
		assert.are.same({ { "1" }, { "2" }, { "3" } }, view.rows)
	end)

	it("keeps one result per statement and moves between them", function()
		local run = helpers.run("select 'one' as a; update people set age = 1 where id = 1; select 'three' as c")
		assert.are.equal(3, #run.views)
		assert.are.equal(3, run.shown)
		assert.is_truthy(helpers.result_lines()[2]:match("three"))

		workbench.prev_result()
		assert.are.equal(2, run.shown)
		assert.is_truthy(table.concat(helpers.result_lines(), "\n"):match("1 row updated"))

		workbench.prev_result()
		assert.is_truthy(helpers.result_lines()[2]:match("one"))
		workbench.prev_result() -- before the first: stays
		assert.are.equal(1, run.shown)
	end)

	it("adds a history entry per statement", function()
		local history = require("database.core.history")
		local before = #history.get_all()
		helpers.run("select 1; select 2; select 3")
		assert.are.equal(before + 3, #history.get_all())
	end)

	it("shows an error and stops the run there", function()
		local run = helpers.run("select 1; select * from nope; select 3")
		assert.are.equal(2, #run.views)
		assert.is_truthy(run.views[2].error:match("no such table"))
		assert.is_truthy(table.concat(helpers.result_lines(), "\n"):match("Query Error"))
	end)

	it("keeps a transaction open across runs and reports it", function()
		helpers.run("begin; update people set name = 'changed' where id = 1")
		assert.are.equal("active", executor.tx(wb.url))
		assert.is_truthy(vim.wo[wb.result_win].winbar:match("TX"))

		helpers.run("rollback")
		assert.are.equal("idle", executor.tx(wb.url))
		local run = helpers.run("select name from people where id = 1")
		assert.are.same({ { "ada" } }, run.views[1].rows)
	end)

	it("lists the tables and columns in the sidebar's schema", function()
		local schema = require("database.core.schema")
		local tables = schema.get_tables(wb.url, "main")
		assert.are.same({ { name = "people", type = "table" } }, tables)
		local columns = schema.get_columns(wb.url, "people")
		assert.are.equal(3, #columns)
		assert.is_true(columns[1].is_primary)
		assert.are.equal("name", columns[2].name)
	end)
end)
