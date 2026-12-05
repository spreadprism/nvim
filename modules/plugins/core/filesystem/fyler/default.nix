# fyler file explorer: a start plugin, set up from ./init.lua (order 1000) so it hijacks
# directory buffers (`nvim <dir>`, `:e <dir>`) like netrw would.
# Only built when `filesystem = "fyler"` (the default, see ../default.nix).
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: {
    config = lib.mkIf (config.filesystem == "fyler") {
      specs.fyler.data = config.nvim-lib.neovimPlugins.fyler;
      # filesystem features (../default.nix)
      info = {
        filesystem_dir_buffer = "Fyler root_path=%s";
        filesystem_dir_cwd = "Fyler root_path=%s";
      };
    };
  };
}
