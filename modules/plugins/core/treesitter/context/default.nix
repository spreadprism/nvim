# nvim-treesitter-context: the enclosing scopes (function, class, ...) pinned at the top of the
# window, lazy: lze loads it on DeferredUIEnter. Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.treesitter-context = {
      data = config.nvim-lib.neovimPlugins.treesitter-context;
      lazy = true;
    };
    # tokyonight's highlight groups for it (plugins/core/ui/colorscheme/tokyonight)
    info.tokyonight.plugins.treesitter-context = true;
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
