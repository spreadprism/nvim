# tokyonight colorscheme: a start plugin (a colorscheme can't be lazy), configured from ./init.lua.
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
      specs.tokyonight.data = config.nvim-lib.neovimPlugins.tokyonight;
    };
  };
}
