# catppuccin colorscheme: a start plugin (a colorscheme can't be lazy), configured from ./init.lua.
# Only built when `colorscheme = "catppuccin"` (see ../default.nix).
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: {
    config = lib.mkIf (config.colorscheme == "catppuccin") {
      specs.catppuccin.data = config.nvim-lib.neovimPlugins.catppuccin;
    };
  };
}
