# nvim-web-devicons: lazy plugin, loaded by lze the first time something requires
# `nvim-web-devicons` (./init.lua, order 300 registered by ../default.nix), then set up with
# the custom tables from ../_*.nix.
# Only built when `icons = "devicon"` (the default, see ../default.nix).
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: {
    config = lib.mkIf (config.icons == "devicon") {
      specs.nvim-web-devicons = {
        data = config.nvim-lib.neovimPlugins.nvim-web-devicons;
        lazy = true;
      };
    };
  };
}
