# oil file explorer + oil-git status signs: start plugins, so `nvim <dir>` opens in oil (./init.lua).
# Only built when `filesystem = "oil"` (see ../default.nix).
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: {
    config = lib.mkIf (config.filesystem == "oil") {
      specs.oil = with config.nvim-lib.neovimPlugins; [
        oil
        {
          name = "oil-git";
          data = oil-git;
        }
      ];
      # filesystem features (../default.nix); `:Oil` alone already opens the buffer's dir,
      # and handles oil:// buffers (goes to the parent)
      info = {
        filesystem_dir_buffer = "Oil";
        filesystem_dir_cwd = "Oil %s";
      };
    };
  };
}
