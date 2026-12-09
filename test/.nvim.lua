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
