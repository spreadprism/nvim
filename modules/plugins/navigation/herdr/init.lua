-- Only inside herdr. (Not lze's `enabled`: the `for_cat` handler overwrites it.)
if vim.env.HERDR_ENV then
	lze.load({
		"herdr",
		event = "DeferredUIEnter",
		cmd = { "HerdrNavigateLeft", "HerdrNavigateDown", "HerdrNavigateUp", "HerdrNavigateRight" },
		after = function()
			require("herdr").setup({
				set_keymaps = false,
				helper = "herdr-navigator",
			})
		end,
	})

	wk.add({
		{ "<C-Left>", "<cmd>HerdrNavigateLeft<cr>", mode = "n", desc = "Navigate left" },
		{ "<C-Down>", "<cmd>HerdrNavigateDown<cr>", mode = "n", desc = "Navigate down" },
		{ "<C-Up>", "<cmd>HerdrNavigateUp<cr>", mode = "n", desc = "Navigate up" },
		{ "<C-Right>", "<cmd>HerdrNavigateRight<cr>", mode = "n", desc = "Navigate right" },
	})
end
