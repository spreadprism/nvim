-- [[ lze ]]
-- Global lazy loader: lze with the lzextras helpers (lze.lsp, lze.keymap, lze.debug, ...)
--   lze.load({ "plugin", for_cat = "spec", cmd = "Cmd", after = function() ... end })
---@module 'lzextras'
---@type lzextras | lze
_G.lze = setmetatable(require("lze"), getmetatable(require("lzextras")))

-- [[ lze handlers ]]
lze.register_handlers({
	{
		-- `auto_enable = true | "name" | { "names" }`
		-- disables the spec if the plugin(s) were not installed by nix
		spec_field = "auto_enable",
		set_lazy = false,
		modify = function(plugin)
			if not nixInfo.isNix then
				return plugin
			end
			local names = plugin.auto_enable
			if names == true then
				names = { plugin.name }
			elseif type(names) == "string" then
				names = { names }
			elseif type(names) ~= "table" then
				return plugin
			end
			for _, name in ipairs(names) do
				if not nixInfo.get_nix_plugin_path(name) then
					plugin.enabled = false
					break
				end
			end
			return plugin
		end,
	},
	{
		-- `for_cat = "spec"`: enabled only if that top level nix spec is enabled
		spec_field = "for_cat",
		set_lazy = false,
		modify = function(plugin)
			if nixInfo.isNix and type(plugin.for_cat) == "string" then
				plugin.enabled = nixInfo(false, "settings", "cats", plugin.for_cat)
			end
			return plugin
		end,
	},
})
