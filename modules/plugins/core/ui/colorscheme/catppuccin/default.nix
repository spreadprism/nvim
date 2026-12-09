# catppuccin colorscheme, configured from ./init.lua. Compiled at build time by default (../default.nix):
# the plugin is then installed lazy and never loaded.
# Only built when `colorscheme = "catppuccin"` (see ../default.nix).
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: {
    config = lib.mkIf (config.colorscheme == "catppuccin") {
      specs.catppuccin = {
        data = config.nvim-lib.neovimPlugins.catppuccin;
        # compiled (../default.nix): only the build runs it
        lazy = config.compile_colorscheme;
      };
    };
  };
}
