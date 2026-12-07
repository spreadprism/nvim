# treesj: split / join blocks (tables, argument lists, ...) from the treesitter tree, lazy: lze
# loads it on `:TSJSplit` / `:TSJJoin` (the `gs` / `gj` keymaps). Uses plain vim.treesitter:
# works where a parser exists (plugins/core/treesitter). Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.treesj = {
      data = config.nvim-lib.neovimPlugins.treesj;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
