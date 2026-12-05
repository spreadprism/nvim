# `nixInfo` global (./init.lua): must exist before anything else in init.lua reads it.
{
  flake.wrappers.neovim = {config, ...}: {
    initLua.modules.${config.nvim-lib.moduleName ./.}.order = 100;
  };
}
