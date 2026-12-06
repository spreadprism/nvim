-- `on_colors` / `on_highlights` options of any module (../default.nix)
local overrides = nixInfo({}, "info", "colorscheme")

require("catppuccin").setup({
	flavour = "mocha",
	transparent_background = true,
	float = {
		transparent = true,
	},
	-- integrations for installed plugins are detected automatically
	auto_integrations = true,
	color_overrides = { all = overrides.on_colors or {} },
	custom_highlights = function(colors)
		local highlights = {}
		for group, spec in pairs(overrides.on_highlights or {}) do
			spec = vim.deepcopy(spec)
			-- a palette name ("mauve") becomes its color
			for _, key in ipairs({ "fg", "bg", "sp" }) do
				if type(spec[key]) == "string" and type(colors[spec[key]]) == "string" then
					spec[key] = colors[spec[key]]
				end
			end
			highlights[group] = spec
		end
		return highlights
	end,
})
vim.cmd.colorscheme("catppuccin")
