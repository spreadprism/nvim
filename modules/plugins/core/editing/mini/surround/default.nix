# mini.surround: add / delete / replace surroundings (`sa` / `ds` / `cs`), lazy: lze loads it
# on DeferredUIEnter. Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs."mini.surround" = {
      data = config.nvim-lib.neovimPlugins."mini.surround";
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
