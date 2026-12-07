# mini.surround: add / delete / replace surroundings (`sa` / `ds` / `cs`), lazy: lze loads it
# on DeferredUIEnter. From nixpkgs like the blink plugins: its `pname` is the lua module name,
# used as the spec name. Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs."mini.surround" = {
      data = pkgs.vimPlugins.mini-surround;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
