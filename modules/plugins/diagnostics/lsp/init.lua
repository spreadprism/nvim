-- shared symbols, from plugins/core/symbols
local symbols = nixInfo({}, "info", "symbols")

-- plugin
lze.load({ "lspconfig" })

-- lsp configuration
vim.lsp.config("*", {
	root_markers = { ".nvim.lua", ".git" },
})
vim.lsp.enable(nixInfo({}, "info", "lsp", "servers"))

-- keymaps (`:lsp` is built into neovim 0.12, no plugin needed)
wk.add({
	{ "<leader>l", group = "lsp" },
	{ "<leader>li", "<cmd>checkhealth vim.lsp<cr>", mode = "n", desc = "info" },
	{ "<leader>lr", "<cmd>lsp restart<cr>", mode = "n", desc = "restart" },
})

vim.keymap.del("n", "gra")
vim.keymap.del("n", "grn")
vim.keymap.del("n", "gri")
vim.keymap.del("n", "grr")
vim.keymap.del("n", "grt")

-- diagnostics config
vim.diagnostic.config({
	virtual_text = {
		enabled = true,
		prefix = "●",
	},
	update_in_insert = true,
	underline = true,
	severity_sort = true,
	float = {
		border = "rounded",
		header = "",
		prefix = "",
	},
	signs = {
		--support diagnostic severity / diagnostic type name
		text = {
			[vim.diagnostic.severity.ERROR] = symbols.error,
			[vim.diagnostic.severity.WARN] = symbols.warning,
			[vim.diagnostic.severity.HINT] = symbols.hint,
			[vim.diagnostic.severity.INFO] = symbols.info,
		},
	},
})
vim.lsp.log.set_level(vim.env.NVIM_LSP_LOG_LEVEL or "OFF")
