# mini.move: move the selection / current line with <M-h/j/k/l> (mini's default mappings),
# lazy: lze loads it on DeferredUIEnter. Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs."mini.move" = {
      data = config.nvim-lib.neovimPlugins."mini.move";
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
