-- `on_colors` / `on_highlights` options of any module, and the repo names of the enabled
-- plugins (../default.nix)
local overrides = nixInfo({}, "info", "colorscheme")

-- Plugin highlight groups of the installed plugins only: `all` would define every plugin
-- tokyonight knows (~1000 highlights), `auto` needs lazy.nvim. Its table is keyed by repo name,
-- like `overrides.plugins`. `info.tokyonight.plugins.<group>` forces a group on / off.
local groups = require("tokyonight.groups").plugins
local plugins = {}
for _, repo in ipairs(overrides.plugins or {}) do
	if groups[repo] then
		plugins[groups[repo]] = true
	end
end
plugins = vim.tbl_extend("force", plugins, nixInfo({}, "info", "tokyonight", "plugins"))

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
