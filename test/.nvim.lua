-- nvim_dev's workspace file (modules/plugins/core/workspace). Not trusted by default: open it,
-- `:trust`, then `:WorkspaceReload` (<localleader>r). Once trusted, saving it keeps it trusted.
-- `:WorkspaceFixture` / <localleader>w exist while it is loaded and are gone after a `:cd ..`.
-- `lsp.config` is left out: it loads `vim.lsp` at startup, which would show in the profiles.
vim.api.nvim_create_user_command("WorkspaceFixture", function()
	vim.notify("workspace root: " .. workspace.root)
end, { desc = "test/.nvim.lua is loaded" })

vim.api.nvim_create_autocmd("BufWritePost", {
	pattern = "*.fixture",
	callback = function(args)
		vim.notify("saved " .. args.file)
	end,
})

wk.add({ { "<localleader>w", "<cmd>WorkspaceFixture<cr>", desc = "Workspace fixture" } })

vim.o.makeprg = "just"

dap.config("go", {
	{ name = "fixture", program = vim.fs.joinpath(workspace.root, "go") },
})

-- the maven fixture (./java), built and run by the IntelliJ server
dap.config("java", {
	{ name = "java fixture", file = "java/src/main/java/dev/neonix/fixture/App.java" },
	{ name = "java fixture (run)", file = "java/src/main/java/dev/neonix/fixture/App.java", noDebug = true },
})

-- dbab connections of the workspace (plugins/database/dbab): `:Dbab` / <leader>bb. Their
-- databases: ./compose.yaml, started / stopped as an overseer task (<M-t> shows its output).
local compose = vim.fs.joinpath(workspace.root, "compose.yaml")

---@param ... string `docker compose` arguments
local function docker_compose(...)
	local args = { ... }
	return function()
		require("overseer")
			.new_task({
				name = "docker compose " .. args[1],
				cmd = vim.list_extend({ "docker", "compose", "-f", compose }, args),
				cwd = workspace.root,
				components = { "default" },
			})
			:start()
	end
end

vim.api.nvim_create_user_command("DbUp", docker_compose("up", "-d", "--wait"), { desc = "Start the test databases" })
vim.api.nvim_create_user_command("DbDown", docker_compose("down"), { desc = "Stop the test databases" })
wk.add({
	{ "<localleader>d", group = "databases" },
	{ "<localleader>du", "<cmd>DbUp<cr>", desc = "Start the test databases" },
	{ "<localleader>dd", "<cmd>DbDown<cr>", desc = "Stop the test databases" },
})

db.connection("mysql", {
	name = "mysql-test",
	username = "root",
	password = "root",
	db = "testdb",
})
db.connection("postgres", { name = "postgres-test", username = "postgres", password = "postgres" })

fmt.java = false
lint.java = false
