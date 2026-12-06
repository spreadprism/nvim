-- [[ lze ]]
-- Global lazy loader: lze with the lzextras helpers (lze.lsp, lze.keymap, lze.debug, ...)
--   lze.load({ "plugin", cmd = "Cmd", after = function() ... end })
-- Every spec gets two defaults from its name (see "lze defaults" below):
--   for_cat    = "<name>"   only enabled when nix built that plugin
--   on_require = "<name>"   loaded by `require("<name>")` (pin name = lua module name)
---@module 'lzextras'
---@type lzextras | lze
_G.lze = setmetatable(require("lze"), getmetatable(require("lzextras")))

-- [[ lze defaults ]]
-- `injects` gives every spec these fields unless it sets them itself; `true` stands for the
-- spec's own name, resolved by the `for_cat` handler below (injects are static values).
-- `on_require` makes a spec lazy: one that has to load right away sets `lazy = false`.
vim.g.lze = { injects = { for_cat = true, on_require = true } }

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
		-- `for_cat = "spec"`: enabled only if that top level nix spec is enabled.
		-- Also where the `true` defaults of `for_cat` / `on_require` become the spec's name:
		-- modify hooks all run before any handler reads the spec.
		spec_field = "for_cat",
		set_lazy = false,
		modify = function(plugin)
			if plugin.for_cat == true then
				plugin.for_cat = plugin.name
			end
			if plugin.on_require == true then
				plugin.on_require = plugin.name
			end
			if nixInfo.isNix and type(plugin.for_cat) == "string" then
				plugin.enabled = nixInfo(false, "settings", "cats", plugin.for_cat)
			end
			return plugin
		end,
	},
})
