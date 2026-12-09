# gitsigns: git hunks in the sign column / line numbers, inline blame, hunk preview, lazy: lze
# loads it on DeferredUIEnter or `:Gitsigns` (setup attaches the buffers already open). Its
# per-buffer counts feed the statusline (heirline, redrawn on `User GitSignsUpdate`) and the
# scrollbar marks. Configured from
# ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.gitsigns = {
      data = config.nvim-lib.neovimPlugins.gitsigns;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
