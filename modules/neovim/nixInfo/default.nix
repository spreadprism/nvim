# `nixInfo` global (./init.lua): must exist before anything else in init.lua reads it.
# ./_meta.lua types it for LuaLS (lazydev library on the word `nixInfo`).
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    lazydev.libraries = [
      {
        path = "${pkgs.writeTextDir "lua/meta/nixInfo.lua" (builtins.readFile ./_meta.lua)}";
        words = ["nixInfo"];
      }
    ];
    initLua.modules.${config.nvim-lib.moduleName ./.}.order = 100;
  };
}
