# neogen: annotation / docstring generator from the treesitter tree (`gca`), lazy: lze loads it
# on `require("neogen")` from the keymap. Fills the annotation as a luasnip snippet
# (plugins/core/editing/luasnip). Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.neogen = {
      data = config.nvim-lib.neovimPlugins.neogen;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
