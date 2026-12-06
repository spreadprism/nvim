-- Plugin highlight groups are opt-in: a plugin's nix module sets
-- `info.tokyonight.plugins.<group> = true;` (see ./default.nix). `all` would define the
-- groups of every plugin tokyonight knows (~1000 highlights), `auto` needs lazy.nvim.
local plugins = nixInfo({}, "info", "tokyonight", "plugins")
-- `on_colors` / `on_highlights` options of any module (../default.nix)
local overrides = nixInfo({}, "info", "colorscheme")

require("tokyonight").setup({
	style = "storm",
	styles = {
		floats = "transparent",
	},
	transparent = true,
	plugins = vim.tbl_extend("force", plugins, { all = false, auto = false }),
	on_colors = function(colors)
		for name, color in pairs(overrides.on_colors or {}) do
			colors[name] = color
		end
	end,
	on_highlights = function(highlights, colors)
		for group, spec in pairs(overrides.on_highlights or {}) do
			spec = vim.deepcopy(spec)
			-- a palette name ("blue") becomes its color
			for _, key in ipairs({ "fg", "bg", "sp" }) do
				if type(spec[key]) == "string" and type(colors[spec[key]]) == "string" then
					spec[key] = colors[spec[key]]
				end
			end
			highlights[group] = spec
		end
	end,
})
vim.cmd.colorscheme("tokyonight")
