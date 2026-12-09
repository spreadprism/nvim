lze.load({
	"overseer",
	cmd = { "OverseerRun", "OverseerToggle", "OverseerOpen", "OverseerShell", "OverseerTaskAction" },
	after = function()
		require("overseer").setup({
			-- enabled when dap loads instead (below): setup must not load dap
			dap = false,
			-- task providers: cargo, vscode, make and just only
			disable_template_modules = {
				"overseer.template.cargo-make",
				"overseer.template.composer",
				"overseer.template.deno",
				"overseer.template.devenv",
				"overseer.template.mage",
				"overseer.template.mise",
				"overseer.template.mix",
				"overseer.template.npm",
				"overseer.template.rake",
				"overseer.template.task",
				"overseer.template.tox",
			},
			form = {
				border = "rounded",
			},
			task_win = {
				border = "rounded",
			},
			component_aliases = {
				-- notify on failure only
				default = {
					"on_exit_set_status",
					{ "on_complete_notify", statuses = { "FAILURE" } },
					{ "on_complete_dispose", require_view = { "SUCCESS", "FAILURE" } },
				},
			},
			task_list = {
				direction = "right",
				keymaps = {
					["<C-q>"] = "<CMD>close<CR>",
					["<Up>"] = "keymap.prev_task",
					["<Down>"] = "keymap.next_task",
					["<CR>"] = { "keymap.open", opts = { dir = "float" }, desc = "Open task output in float" },
					["<M-Tab>"] = { "keymap.open", opts = { dir = "tab" }, desc = "Open task output in tab" },
					["e"] = "keymap.run_action",
				},
			},
		})
	end,
})

-- preLaunchTask / postDebugTask of a debug configuration (plugins/debugging/dap)
vim.api.nvim_create_autocmd("User", {
	pattern = "DapSetup",
	once = true,
	callback = function()
		require("overseer").enable_dap()
	end,
})

--- Overseer's own search dir: the directory of a file buffer, else the cwd.
---@return string
local function search_dir()
	if vim.bo.buftype == "" then
		local bufname = vim.api.nvim_buf_get_name(0)
		if bufname ~= "" then
			return vim.fn.fnamemodify(bufname, ":p:h")
		end
	end
	return vim.fn.getcwd()
end

--- The most recently started task, nil (with a warning) when there is none.
---@return overseer.Task?
local function last_task()
	local tasks = require("overseer").list_tasks({
		sort = require("overseer.task_list").sort_newest_first,
	})
	if vim.tbl_isempty(tasks) then
		vim.notify("No tasks available", vim.log.levels.WARN)
		return nil
	end
	return tasks[1]
end

--- Run a task, always through the template picker. `overseer.run_task()` runs a single match
--- right away and has no option against it, so the templates are listed here and the choice
--- is handed back to run_task by name (which keeps its build / parameter prompts).
local function run_task()
	local overseer = require("overseer")
	require("overseer.template").list({ dir = search_dir(), filetype = vim.bo.filetype }, function(templates)
		templates = vim.tbl_filter(function(tmpl)
			return not tmpl.hide
		end, templates)
		if #templates == 0 then
			vim.notify("No task templates found", vim.log.levels.WARN)
			return
		end
		vim.ui.select(templates, {
			prompt = "Tasks:",
			kind = "overseer_template",
			format_item = function(tmpl)
				return tmpl.desc and ("%s (%s)"):format(tmpl.name, tmpl.desc) or tmpl.name
			end,
		}, function(tmpl)
			if not tmpl then
				return
			end
			overseer.run_task({ name = tmpl.name }, function(_, err)
				if err then
					vim.notify(err, vim.log.levels.ERROR)
				end
			end)
		end)
	end)
end

--- Prompt for a shell command and run it as a task, named after the command.
local function run_cmd()
	local cwd = search_dir()
	vim.ui.input({ prompt = "Command: ", completion = "shellcmdline" }, function(cmd)
		if not cmd or vim.trim(cmd) == "" then
			return
		end
		require("overseer").new_task({ cmd = cmd, name = cmd, cwd = cwd }):start()
	end)
end

--- Run one of overseer's built-in actions on the most recent task.
---@param action string
local function on_last(action)
	return function()
		local task = last_task()
		if task then
			require("overseer").run_action(task, action)
		end
	end
end

wk.add({
	{ "<M-t>", run_task, mode = "n", desc = "Run task" },
	{ "<leader>!", run_cmd, mode = "n", desc = "Run command" },
	{ "<leader>t", group = "tasks" },
	{
		"<leader>te",
		function()
			require("overseer").toggle()
		end,
		mode = "n",
		desc = "Tasks explorer",
	},
	{ "<leader>to", on_last("open float"), mode = "n", desc = "Open last task in float" },
	{ "<leader>tl", on_last("restart"), mode = "n", desc = "Rerun last task" },
})

-- in the task list
vim.api.nvim_create_autocmd("FileType", {
	group = vim.api.nvim_create_augroup("overseer_list_keys", { clear = true }),
	pattern = "OverseerList",
	callback = function(args)
		wk.add({ { "r", run_task, mode = "n", desc = "Run task", buffer = args.buf } })
	end,
})
