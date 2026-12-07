# OSC 52 clipboard over SSH: neovim's own provider (vim.ui.clipboard.osc52), no plugin.
# ./init.lua (order 1000) sets `vim.g.clipboard` only in an SSH session.
{
  flake.wrappers.neovim = {config, ...}: {
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
