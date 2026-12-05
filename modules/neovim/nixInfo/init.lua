-- [[ nixInfo ]]
-- Global accessor for values passed from nix:
--   nixInfo(default, "settings", "cats", "lua")
-- Falls back to `default` when not running the nix-built neovim.
-- Top-level tables can also be indexed directly: nixInfo.info.<key> (nil when unset).
do
	local ok
	ok, _G.nixInfo = pcall(require, vim.g.nix_info_plugin_name)
	if not ok then
		-- same top-level shape as the nix table, so field access doesn't index nil
		package.loaded[vim.g.nix_info_plugin_name] = setmetatable({
			info = {},
			settings = { cats = {} },
			plugins = { start = {}, lazy = {} },
		}, {
			__call = function(_, default)
				return default
			end,
		})
		_G.nixInfo = require(vim.g.nix_info_plugin_name)
	end
	nixInfo.isNix = vim.g.nix_info_plugin_name ~= nil
	function nixInfo.get_nix_plugin_path(name)
		return nixInfo(nil, "plugins", "lazy", name) or nixInfo(nil, "plugins", "start", name)
	end
end
