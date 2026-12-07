# blink.lib: shared lua library of blink.cmp and blink.pairs (config, logging, loading their
# native libs). Lazy: loaded on the first `require("blink.lib")`, which they do when they load
# (./init.lua, order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs."blink.lib" = {
      data = config.nvim-lib.neovimPlugins."blink.lib";
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
