# smart-paste: pasted lines land at the indent of where they are pasted (indentexpr, then
# treesitter, then heuristics), lazy: lze loads it on DeferredUIEnter. Configured from ./init.lua
# (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.smart-paste = {
      data = config.nvim-lib.neovimPlugins.smart-paste;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
