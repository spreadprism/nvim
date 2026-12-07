# nvim-treesitter-context: the enclosing scopes (function, class, ...) pinned at the top of the
# window, lazy: lze loads it on DeferredUIEnter. From nixpkgs. Configured from ./init.lua
# (order 1000).
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs.treesitter-context = {
      data = pkgs.vimPlugins.nvim-treesitter-context;
      # pack dir name (default: the nixpkgs pname, `nvim-treesitter-context`): the lua module
      # name, which lze `packadd`s and `on_require`s
      pname = "treesitter-context";
      lazy = true;
    };
    # tokyonight's highlight groups for it (plugins/core/ui/colorscheme/tokyonight)
    info.tokyonight.plugins.treesitter-context = true;
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
