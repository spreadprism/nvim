# herdr.nvim: move between neovim windows and herdr panes with the same keys (<C-arrows>),
# lazy: lze loads it on DeferredUIEnter, only inside herdr (`HERDR_ENV`). Configured from
# ./init.lua (order 1000).
# Navigation runs `herdr-navigator`, a small rust helper shipped as source in the plugin; the
# plugin would `cargo build` it inside its own (read-only) store dir, so nix builds it here from
# the same pin and puts it on PATH.
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: let
    src = config.nvim-lib.neovimPlugins.herdr;
    navigator = pkgs.rustPlatform.buildRustPackage {
      pname = "herdr-navigator";
      version = "0.1.0";
      inherit src;
      cargoLock.lockFile = "${src}/Cargo.lock";
      meta.mainProgram = "herdr-navigator";
    };
  in {
    specs.herdr = {
      data = src;
      lazy = true;
      runtimePkgs = [navigator];
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
