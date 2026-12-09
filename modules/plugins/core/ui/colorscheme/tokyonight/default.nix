# tokyonight colorscheme, configured from ./init.lua. Compiled at build time by default (../default.nix):
# the plugin is then installed lazy and never loaded.
# Only built when `colorscheme = "tokyonight"` (the default, see ../default.nix).
#
# Plugin highlights: ./init.lua enables the groups of every enabled plugin, from
# `info.colorscheme.plugins` (../default.nix). To force one on / off:
#   info.tokyonight.plugins.<group> = true / false;
# `<group>` is tokyonight's group name, the file name in its `lua/tokyonight/groups/`.
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: {
    config = lib.mkIf (config.colorscheme == "tokyonight") {
      specs.tokyonight = {
        data = config.nvim-lib.neovimPlugins.tokyonight;
        # compiled (../default.nix): only the build runs it
        lazy = config.compile_colorscheme;
      };
    };
  };
}
