-- Editing the grid by row id (the hidden `/<id> ` of each line), on SQLite.
local helpers = require("helpers")
local workbench = require("database.ui.workbench")
local editable = require("database.ui.editable")

describe("editing the grid", function()
	local wb

	--- Write the edits of the grid like `:w` + confirm does, and wait for it.
	---@return string[] statements
	local function write()
		local buf = wb.result_buf
		local statements, err, prepared = editable.statements(buf)
		assert(not err, err)
		local done, ok, apply_err = false, nil, nil
		editable.apply(buf, prepared, function(o, e)
			done, ok, apply_err = true, o, e
		end)
		helpers.wait(function()
			return done
		end, "the write")
		assert(ok, apply_err)
		return statements
	end

	---@param query string
	---@return any[][]
	local function rows(query)
		return helpers.run(query).views[1].rows
	end

	local function in_grid(keys)
		vim.api.nvim_set_current_win(wb.result_win)
		vim.cmd("normal! " .. vim.api.nvim_replace_termcodes(keys, true, false, true))
	end

	before_each(function()
		helpers.setup({
			connections = { helpers.sqlite("lite") },
			layout = { { "sidebar", "editor" }, { "result", "history" } },
			history = { persist = false },
		})
		wb = workbench.open_for("lite")
		helpers.run([[
			create table people (id integer primary key, name text, age integer);
			insert into people (name, age) values ('ada', 36), ('grace', 85), ('linus', 54);
		]])
	end)

	after_each(function()
		helpers.close_all()
	end)

	it("gives every line a hidden id, the header 0", function()
		helpers.run("select id, name from people order by id")
		local lines = helpers.result_lines()
		assert.is_truthy(lines[1]:match("^/0 "))
		assert.is_truthy(lines[2]:match("^/1 .*ada"))
		assert.is_truthy(lines[4]:match("^/3 .*linus"))
		assert.are.equal(3, vim.wo[wb.result_win].conceallevel)
	end)

	it("turns an edited cell, a deleted line and a new line into SQL", function()
		helpers.run("select id, name, age from people order by id")
		in_grid("2G")
		vim.cmd([[2s/ada/eve/]])
		in_grid("3Gdd") -- grace
		vim.api.nvim_buf_set_lines(wb.result_buf, -1, -1, false, { " | tim | 7" })

		local statements = write()
		assert.are.equal(3, #statements)
		assert.is_truthy(statements[1]:match("^DELETE"))
		assert.is_truthy(statements[2]:match("^UPDATE"))
		assert.is_truthy(statements[3]:match("^INSERT"))
		assert.are.same(
			{ { "eve", "36" }, { "linus", "54" }, { "tim", "7" } },
			rows("select name, age from people order by id")
		)
	end)

	it("keeps a row moved with dd / p the same row", function()
		helpers.run("select id, name, age from people order by id")
		in_grid("2Gddp")
		local statements, err = editable.statements(wb.result_buf)
		assert.is_nil(err)
		assert.are.same({}, statements)
	end)

	it("yanks without the ids, and a yanked row put back is a new row", function()
		helpers.run("select name, age from people order by id")
		in_grid("2Gyy")
		assert.is_falsy(vim.fn.getreg('"'):match("^/%d"))
		assert.is_truthy(vim.fn.getreg('"'):match("ada"))

		in_grid("p")
		local statements, err = editable.statements(wb.result_buf)
		assert.is_nil(err)
		-- no key in the result: rows can only be added
		assert.are.equal(1, #statements)
		assert.is_truthy(statements[1]:match("^INSERT"))
	end)

	it("adds rows to a result without the key", function()
		helpers.run("select name from people order by id")
		assert.is_truthy(editable.state(wb.result_buf).insert_only)
		vim.api.nvim_buf_set_lines(wb.result_buf, -1, -1, false, { "bob" })
		write()
		assert.are.same({ { "4" } }, rows("select count(*) from people"))
		assert.are.same({ { "bob" } }, rows("select name from people where id = 4"))
	end)

	it("refuses to change or delete rows without the key", function()
		helpers.run("select name from people order by id")
		in_grid("2Gdd")
		local _, err = editable.statements(wb.result_buf)
		assert.is_truthy(err and err:match("only be added"))
	end)

	it("edits a cell in its float, a value of several lines", function()
		local cell = require("database.ui.cell")
		helpers.run("select id, name from people order by id")
		vim.api.nvim_set_current_win(wb.result_win)
		local line = vim.api.nvim_buf_get_lines(wb.result_buf, 2, 3, false)[1]
		vim.api.nvim_win_set_cursor(wb.result_win, { 3, line:find("grace", 1, true) })

		cell.toggle(wb.result_win)
		local float = vim.api.nvim_get_current_win()
		assert.are_not.equal(wb.result_win, float)
		assert.are.same({ "grace" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
		vim.api.nvim_buf_set_lines(0, 0, -1, false, { "grace", "hopper" })
		cell.toggle(wb.result_win)

		assert.are.equal(wb.result_win, vim.api.nvim_get_current_win())
		assert.is_truthy(vim.api.nvim_buf_get_lines(wb.result_buf, 2, 3, false)[1]:match("grace hopper"))
		write()
		assert.are.same({ { "grace\nhopper" } }, rows("select name from people where id = 2"))
	end)
end)
