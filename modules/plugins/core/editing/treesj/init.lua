-- Split / join the node under the cursor. `setup` creates the commands: lze's stub commands
-- load the plugin, then run the real one.
lze.load({
	"treesj",
	cmd = { "TSJSplit", "TSJJoin", "TSJToggle" },
	after = function()
		require("treesj").setup({
			-- no `<space>m` / `<space>j` / `<space>s`
			use_default_keymaps = false,
		})
	end,
})

-- replace neovim's `gs` (sleep) and `gj` (down a screen line)
wk.add({
	{ "gs", "<cmd>TSJSplit<cr>", mode = "n", desc = "Split block" },
	{ "gj", "<cmd>TSJJoin<cr>", mode = "n", desc = "Join block" },
})
