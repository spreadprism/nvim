# mini.ai: extended `a` / `i` text objects, including treesitter ones, lazy: lze loads it on
# DeferredUIEnter. From nixpkgs like the blink plugins: its `pname` is the lua module name, used as the
# spec name. The treesitter objects read the `textobjects` queries of nvim-treesitter-textobjects
# (plugins/core/treesitter/textobjects), loaded right before mini.ai (lze `dep_of`).
# Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs."mini.ai" = {
      data = pkgs.vimPlugins.mini-ai;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
