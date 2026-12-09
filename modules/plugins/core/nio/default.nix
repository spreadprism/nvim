# nio: async library other plugins `require` (neotest, dapui). Lazy: loaded on the first
# `require("nio")` (./init.lua, order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.nio = {
      data = config.nvim-lib.neovimPlugins.nio;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
