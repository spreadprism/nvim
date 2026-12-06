-- shared symbols, from plugins/core/symbols
local symbols = nixInfo({}, "info", "symbols")

-- plugin
lze.load({ "lspconfig" })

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

-- LSP and diagnostics are set up after the first screen (requiring `vim.lsp` and
-- `vim.diagnostic` costs a few ms of startup). Buffers opened before that still get their
-- server: `vim.lsp.enable` after startup re-runs FileType on every open buffer.
-- (Headless sessions have no UI, so no DeferredUIEnter: no LSP there.)
vim.api.nvim_create_autocmd("User", {
	pattern = "DeferredUIEnter",
	once = true,
	callback = function()
		-- completion capabilities: blink.cmp adds them to `vim.lsp.config("*")` when it loads
		-- (its plugin/ file), which has to happen before the first server starts
		if nixInfo(false, "settings", "cats", "blink.cmp") then
			require("blink.cmp")
		end

		-- lsp configuration
		vim.lsp.config("*", {
			root_markers = { ".nvim.lua", ".git" },
		})
		vim.lsp.enable(nixInfo({}, "info", "lsp", "servers"))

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
	end,
})
