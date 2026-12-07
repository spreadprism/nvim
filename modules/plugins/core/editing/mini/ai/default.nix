# mini.ai: extended `a` / `i` text objects, including treesitter ones, lazy: lze loads it on
# DeferredUIEnter. The treesitter objects read the `textobjects` queries of
# nvim-treesitter-textobjects (plugins/core/treesitter/textobjects), loaded right before mini.ai
# (its `before` hook). Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs."mini.ai" = {
      data = config.nvim-lib.neovimPlugins."mini.ai";
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
