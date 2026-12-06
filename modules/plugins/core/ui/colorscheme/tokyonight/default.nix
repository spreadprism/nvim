# tokyonight colorscheme: a start plugin (a colorscheme can't be lazy), configured from ./init.lua.
# Only built when `colorscheme = "tokyonight"` (the default, see ../default.nix).
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: {
    config = lib.mkIf (config.colorscheme == "tokyonight") {
      specs.tokyonight.data = config.nvim-lib.neovimPlugins.tokyonight;
    };
  };
}
