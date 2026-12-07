# Window resizing: smart-splits (resize by direction, whatever the window's position) driven by
# a submode: `<C-w>r` enters it, then h / j / k / l (or the arrows) resize until <Esc> / q.
# Both lazy: lze loads them on DeferredUIEnter (submode on smart-splits' `require`).
# Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.smart-splits = {
      data = config.nvim-lib.neovimPlugins.smart-splits;
      lazy = true;
    };
    specs.submode = {
      data = config.nvim-lib.neovimPlugins.submode;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
