# blink.pairs: auto pairs, lazy: lze loads it on DeferredUIEnter. Configured from ./init.lua.
{
  flake.wrappers.neovim = {pkgs, ...}: {
    specs."blink.pairs" = {
      data = pkgs.vimPlugins.blink-pairs;
      lazy = true;
    };
    initLua.modules."plugins/core/editing/blink/pairs" = {};
  };
}
