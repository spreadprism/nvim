# oil file explorer + oil-git status signs: start plugins, so `nvim <dir>` opens in oil.
# ./init.lua sets both up and adds the `-` / `_` keymaps.
# Only built when `filesystem = "oil"` (the default, see ../default.nix).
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
    };
  };
}
