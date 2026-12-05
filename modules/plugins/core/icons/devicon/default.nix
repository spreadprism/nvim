# nvim-web-devicons: start plugin (not lazy, every icon consumer needs it), set up from
# ./init.lua (order 250, registered by ../default.nix) with the custom tables from ../*.lua.
# Only built when `icons = "devicon"` (the default, see ../default.nix).
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: {
    config = lib.mkIf (config.icons == "devicon") {
      specs.devicon.data = config.nvim-lib.neovimPlugins.devicon;
    };
  };
}
