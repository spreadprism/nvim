# editor options and leader keys (./init.lua). Runs right after init (0), before
# the loader and every plugin, so mapleader is set before any keymap is defined.
{
  flake.wrappers.neovim = {config, ...}: {
    initLua.modules.${config.nvim-lib.moduleName ./.}.order = 10;
  };
}
