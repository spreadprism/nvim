# grug-far: project-wide search and replace (ripgrep), lazy: lze loads it on `:GrugFar` or the
# first `require("grug-far")` (the <M-r> / <M-R> keymaps). Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs.grug-far = {
      data = config.nvim-lib.neovimPlugins.grug-far;
      lazy = true;
      runtimePkgs = [pkgs.ripgrep];
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
