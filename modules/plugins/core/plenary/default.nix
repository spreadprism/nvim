# plenary: lua helper library other plugins `require` (neotest-plenary, neotest-golang, ...).
# Lazy: loaded on the first `require("plenary...")` (./init.lua, order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.plenary = {
      data = config.nvim-lib.neovimPlugins.plenary;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
