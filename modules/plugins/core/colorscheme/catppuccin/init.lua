require("catppuccin").setup({
	flavour = "mocha",
	transparent_background = true,
	float = {
		transparent = true,
	},
	-- integrations for installed plugins are detected automatically
	auto_integrations = true,
})
vim.cmd.colorscheme("catppuccin")
