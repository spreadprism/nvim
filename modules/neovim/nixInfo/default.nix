# `nixInfo` global: must exist before anything else in init.lua reads it.
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: {
    initLua.content = lib.mkOrder 100 (config.nvim-lib.inlineLua ./base.lua);
  };
}
