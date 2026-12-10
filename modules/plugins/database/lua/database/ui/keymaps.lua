local config = require("database.config")

local M = {}

local workbench

function M.setup(workbench_ref)
	workbench = workbench_ref
end

function M.setup_result_keymaps()
	if not workbench.result_buf then
		return
	end

	local result_opts = { noremap = true, silent = true, buffer = workbench.result_buf }
	local keymaps = config.get().keymaps.result

	---@param lhs string|string[]|false|nil one key, several, or none (false / "")
	---@param desc string
	---@param fn fun()
	local function map(lhs, desc, fn)
		for _, key in ipairs(type(lhs) == "table" and lhs or { lhs }) do
			if type(key) == "string" and key ~= "" then
				vim.keymap.set("n", key, fn, vim.tbl_extend("force", result_opts, { desc = desc }))
			end
		end
	end

	map(keymaps.to_sidebar, "Go to the history / sidebar", function()
		if workbench.history_win and vim.api.nvim_win_is_valid(workbench.history_win) then
			vim.api.nvim_set_current_win(workbench.history_win)
		elseif workbench.sidebar_win and vim.api.nvim_win_is_valid(workbench.sidebar_win) then
			vim.api.nvim_set_current_win(workbench.sidebar_win)
		end
	end)

	map(keymaps.to_editor, "Go to the editor", function()
		if workbench.editor_win and vim.api.nvim_win_is_valid(workbench.editor_win) then
			vim.api.nvim_set_current_win(workbench.editor_win)
		end
	end)

	map(keymaps.open_cell, "Open the cell", function()
		require("database.ui.cell").toggle(workbench.result_win)
	end)
	map(keymaps.view_floating, "View the cell, formatted", function()
		require("database.ui.cell").toggle(workbench.result_win, { view = true })
	end)
	map(keymaps.yank_row, "Yank the row as JSON", function()
		workbench.yank_current_row()
	end)
	map(keymaps.copy_json, "Copy the row as JSON", function()
		workbench.yank_current_row()
	end)
	map(keymaps.clear_modifications, "Clear the unsaved edits", function()
		workbench.clear_modifications()
	end)

	local gridnav = require("database.ui.gridnav")
	map(keymaps.right_cell, "Next cell", function()
		gridnav.move(1, 0)
	end)
	map(keymaps.left_cell, "Previous cell", function()
		gridnav.move(-1, 0)
	end)
	map(keymaps.down_cell, "Cell below", function()
		gridnav.move(0, 1)
	end)
	map(keymaps.up_cell, "Cell above", function()
		gridnav.move(0, -1)
	end)
	map(keymaps.yank_all, "Yank every row as JSON", function()
		workbench.yank_all_rows()
	end)

	map(keymaps.next_page, "Next page of rows", function()
		workbench.next_page()
	end)
	map(keymaps.prev_page, "Previous page of rows", function()
		workbench.prev_page()
	end)
	map(keymaps.next_result, "Next result of the run", function()
		workbench.next_result()
	end)
	map(keymaps.prev_result, "Previous result of the run", function()
		workbench.prev_result()
	end)
	map(keymaps.cancel, "Cancel the running query", function()
		workbench.cancel_query()
	end)

	map(config.get().keymaps.close, "Close the workbench", function()
		workbench.close()
	end)

	map("?", "Show the keymaps", function()
		require("database.ui.help").show_result()
	end)

	require("database.ui.picker").setup_keymaps(workbench.result_buf)
end

---@param buf number
function M.setup_editor_keymaps(buf)
	if not buf or not vim.api.nvim_buf_is_valid(buf) then
		return
	end

	local opts = { noremap = true, silent = true, buffer = buf }
	local keymaps = config.get().keymaps.editor

	---@param mode string
	---@param lhs string|string[]|false|nil one key, several, or none (false / "")
	---@param desc string
	---@param fn fun()
	local function map(mode, lhs, desc, fn)
		for _, key in ipairs(type(lhs) == "table" and lhs or { lhs }) do
			if type(key) == "string" and key ~= "" then
				vim.keymap.set(mode, key, fn, vim.tbl_extend("force", opts, { desc = desc }))
			end
		end
	end

	map("n", config.get().keymaps.execute, "Execute the query", function()
		workbench.execute_query()
	end)

	map("x", keymaps.execute_visual or config.get().keymaps.execute, "Execute the selection", function()
		local query = require("database.utils.selection").get_visual(buf)
		require("database.utils.selection").exit_visual()
		workbench.execute_query({ query = query, visual = true })
	end)

	map("i", keymaps.execute_insert, "Execute the query", function()
		workbench.execute_query()
	end)

	map("n", keymaps.execute_leader, "Execute the query", function()
		workbench.execute_query()
	end)

	map("n", keymaps.cancel, "Cancel the running query", function()
		workbench.cancel_query()
	end)

	map("n", keymaps.save, "Save the query", function()
		workbench.save_current_query()
	end)

	map("i", keymaps.save, "Save the query", function()
		vim.cmd("stopinsert")
		workbench.save_current_query()
	end)

	map("n", keymaps.next_tab, "Next query tab", function()
		workbench.next_tab()
	end)

	map("n", keymaps.prev_tab, "Previous query tab", function()
		workbench.prev_tab()
	end)

	map("n", keymaps.new_tab, "New query tab", function()
		workbench.create_new_tab()
	end)

	map("n", keymaps.close_tab, "Close the query tab", function()
		workbench.close_tab()
	end)

	map("n", keymaps.to_result, "Go to the result", function()
		if workbench.result_win and vim.api.nvim_win_is_valid(workbench.result_win) then
			vim.api.nvim_set_current_win(workbench.result_win)
		elseif workbench.sidebar_win and vim.api.nvim_win_is_valid(workbench.sidebar_win) then
			vim.api.nvim_set_current_win(workbench.sidebar_win)
		end
	end)

	map("n", keymaps.to_sidebar, "Go to the sidebar", function()
		if workbench.sidebar_win and vim.api.nvim_win_is_valid(workbench.sidebar_win) then
			vim.api.nvim_set_current_win(workbench.sidebar_win)
		end
	end)

	map("n", config.get().keymaps.close, "Close the workbench", function()
		workbench.close()
	end)

	map("n", "?", "Show the keymaps", function()
		require("database.ui.help").show_editor()
	end)

	require("database.ui.picker").setup_keymaps(buf)
end

function M.setup_keymaps()
	if workbench.editor_buf then
		M.setup_editor_keymaps(workbench.editor_buf)
	end
end

return M
