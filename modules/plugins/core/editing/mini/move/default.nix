# mini.move: move the selection / current line with <M-h/j/k/l> (mini's default mappings),
# lazy: lze loads it on DeferredUIEnter. From nixpkgs like the blink plugins: its `pname` is the
# lua module name, used as the spec name. Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs."mini.move" = {
      data = pkgs.vimPlugins.mini-move;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
