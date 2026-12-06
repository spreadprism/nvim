-- Plugin highlight groups are opt-in: a plugin's nix module sets
-- `info.tokyonight.plugins.<group> = true;` (see ./default.nix). `all` would define the
-- groups of every plugin tokyonight knows (~1000 highlights), `auto` needs lazy.nvim.
local plugins = nixInfo({}, "info", "tokyonight", "plugins")

require("tokyonight").setup({
	style = "storm",
	styles = {
		floats = "transparent",
	},
	transparent = true,
	plugins = vim.tbl_extend("force", plugins, { all = false, auto = false }),
})
vim.cmd.colorscheme("tokyonight")
