# nightly: neovim itself is the master branch, from the `neovim` pin (nix-community's
# neovim-nightly-overlay, built against our nixpkgs), like the old config's
# `neovim-unwrapped = inputs.neovim.packages.<system>.neovim`. `just update neovim` moves it.
# `nightly = false;` (e.g. in nvim_dev.nix, when master does not build) goes back to nixpkgs'
# release `neovim-unwrapped`. No init.lua.
{inputs, ...}: {
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: {
    options.nightly = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Build neovim from master (the `neovim` pin) instead of nixpkgs' release.";
    };
    config.package = lib.mkIf config.nightly inputs.neovim.packages.${pkgs.stdenv.hostPlatform.system}.neovim;
  };
}
