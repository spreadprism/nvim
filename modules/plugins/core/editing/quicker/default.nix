# quicker: a nicer quickfix / location list (editable, context expand, aligned), lazy: lze loads
# it on DeferredUIEnter or the first `require("quicker")` (<M-q>). Configured from ./init.lua
# (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.quicker = {
      data = config.nvim-lib.neovimPlugins.quicker;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
