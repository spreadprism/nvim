# blink.pairs: auto pairs, lazy: lze loads it on InsertEnter. Configured from ./init.lua.
# Its parser is a rust lib the plugin would `cargo build` / download into its own (read-only)
# store dir: nix builds it from the same pin and puts it where blink.lib looks
# (`lib/libblink_pairs_parser.so`, on the runtimepath). Needs blink.lib (../lib).
{
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: let
    src = config.nvim-lib.neovimPlugins."blink.pairs";
    ext = pkgs.stdenv.hostPlatform.extensions.sharedLibrary;
    parser = pkgs.rustPlatform.buildRustPackage {
      pname = "blink-pairs-parser";
      version = "0.1.0";
      inherit src;
      cargoLock.lockFile = "${src}/Cargo.lock";
      nativeBuildInputs = [pkgs.pkg-config];
      env = {
        # the crate uses nightly features
        RUSTC_BOOTSTRAP = 1;
        # undefined lua symbols come from neovim's luajit at load time
        RUSTFLAGS = lib.optionalString pkgs.stdenv.hostPlatform.isDarwin "-C link-arg=-undefined -C link-arg=dynamic_lookup";
      };
      doCheck = false;
    };
  in {
    specs."blink.pairs" = {
      data = src.overrideAttrs (old: {
        preInstall =
          (old.preInstall or "")
          + ''
            mkdir -p lib
            ln -s ${parser}/lib/libblink_pairs_parser${ext} lib/
          '';
      });
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
