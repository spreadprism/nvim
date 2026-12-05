vim.loader.enable()

-- leader must be set before any plugin defines keymaps
vim.g.mapleader = ' '
vim.g.maplocalleader = ' '

-- [[ nixInfo ]]
-- Global accessor for values passed from nix:
--   nixInfo(default, "settings", "cats", "lua")
-- Falls back to `default` when not running the nix-built neovim.
do
  local ok
  ok, _G.nixInfo = pcall(require, vim.g.nix_info_plugin_name)
  if not ok then
    package.loaded[vim.g.nix_info_plugin_name] = setmetatable({}, {
      __call = function(_, default) return default end,
    })
    _G.nixInfo = require(vim.g.nix_info_plugin_name)
  end
  nixInfo.isNix = vim.g.nix_info_plugin_name ~= nil
  ---@module 'lzextras'
  ---@type lzextras | lze
  nixInfo.lze = setmetatable(require('lze'), getmetatable(require('lzextras')))
  function nixInfo.get_nix_plugin_path(name)
    return nixInfo(nil, 'plugins', 'lazy', name) or nixInfo(nil, 'plugins', 'start', name)
  end
end

-- [[ lze handlers ]]
nixInfo.lze.register_handlers {
  {
    -- `auto_enable = true | "name" | { "names" }`
    -- disables the spec if the plugin(s) were not installed by nix
    spec_field = 'auto_enable',
    set_lazy = false,
    modify = function(plugin)
      if not nixInfo.isNix then return plugin end
      local names = plugin.auto_enable
      if names == true then
        names = { plugin.name }
      elseif type(names) == 'string' then
        names = { names }
      elseif type(names) ~= 'table' then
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
    spec_field = 'for_cat',
    set_lazy = false,
    modify = function(plugin)
      if nixInfo.isNix and type(plugin.for_cat) == 'string' then
        plugin.enabled = nixInfo(false, 'settings', 'cats', plugin.for_cat)
      end
      return plugin
    end,
  },
}
