# Source action keymaps (organize / add missing imports, fix all) for the typescript /
# javascript buffers (./init.lua, order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
