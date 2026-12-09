# tokyonight colorscheme, configured from ./init.lua. Compiled at build time by default (../default.nix):
# the plugin is then installed lazy and never loaded.
# Only built when `colorscheme = "tokyonight"` (the default, see ../default.nix).
#
# Plugin highlights are opt-in. A plugin module that wants its tokyonight groups adds its name,
# whatever the selected colorscheme is (it is only read by ./init.lua):
#   info.tokyonight.plugins.<group> = true;
# `<group>` is tokyonight's group name, the file name in its `lua/tokyonight/groups/`
# (`which-key`, `gitsigns`, `telescope`, `mini_files`, ...). A plugin without such a file has
# no tokyonight highlights to enable.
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
