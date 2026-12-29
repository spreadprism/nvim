# blink.cmp: completion (insert mode and cmdline), lazy: lze loads it on InsertEnter /
# CmdlineEnter; the LSP setup (plugins/diagnostics/lsp, on DeferredUIEnter) requires it first, so
# its capabilities are registered before any server starts. Configured from ./init.lua.
# Its fuzzy matcher is a rust lib the plugin would `cargo build` / download into its own
# (read-only) store dir: nix builds it from the same pin and puts it where blink.lib looks
# (`lib/libblink_cmp_fuzzy.so`, on the runtimepath). Needs blink.lib (../lib).
{inputs, ...}: {
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: let
    src = config.nvim-lib.neovimPlugins."blink.cmp";
    ext = pkgs.stdenv.hostPlatform.extensions.sharedLibrary;
    fuzzy = pkgs.rustPlatform.buildRustPackage {
      pname = "blink-cmp-fuzzy";
      version = "0.1.0";
      # the pin's source, not the built plugin: importCargoLock reads Cargo.lock
      # during evaluation, and reading a build output would build it then
      # (import from derivation), failing for another platform's config
      src = inputs."blink.cmp";
      cargoLock.lockFile = "${inputs."blink.cmp"}/Cargo.lock";
      # build.rs runs `git rev-parse` (fails without a repo, harmlessly)
      nativeBuildInputs = [pkgs.gitMinimal];
      env = {
        # the crate uses nightly features
        RUSTC_BOOTSTRAP = 1;
        # undefined lua symbols come from neovim's luajit at load time
        RUSTFLAGS = lib.optionalString pkgs.stdenv.hostPlatform.isDarwin "-C link-arg=-undefined -C link-arg=dynamic_lookup";
      };
      doCheck = false;
    };
  in {
    specs."blink.cmp" = {
      data = src.overrideAttrs (old: {
        preInstall =
          (old.preInstall or "")
          + ''
            mkdir -p lib
            ln -s ${fuzzy}/lib/libblink_cmp_fuzzy${ext} lib/
          '';
      });
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
