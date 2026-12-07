# undotree: neovim's own (0.12, the `nvim.undotree` optional package), no plugin. ./init.lua
# (order 1000) maps <M-u>, which `packadd`s it on first use.
{
  flake.wrappers.neovim = {config, ...}: {
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
