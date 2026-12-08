# nvim-scrollbar: a scrollbar per window with marks (diagnostics, git hunks once gitsigns is in
# the config), lazy: lze loads it on DeferredUIEnter. Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.scrollbar = {
      data = config.nvim-lib.neovimPlugins.scrollbar;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
