# Extra outputs on top of what the wrappers flake module already exports
# (`wrappers.neovim`, `wrapperModules.neovim`, `packages.<system>.neovim`).
{
  inputs,
  config,
  ...
}: let
  inherit (config.flake) wrappers wrapperModules;
in {
  flake = {
    overlays = {
      neovim = final: _prev: {neovim = wrappers.neovim.wrap {pkgs = final;};};
      default = config.flake.overlays.neovim;
    };
    # `wrappers.neovim.enable = true` in a nixos / home-manager config
    nixosModules = {
      neovim = inputs.wrappers.lib.getInstallModule {
        name = "neovim";
        value = wrapperModules.neovim;
      };
      default = config.flake.nixosModules.neovim;
    };
    homeModules = {
      inherit (config.flake.nixosModules) neovim;
      default = config.flake.homeModules.neovim;
    };
  };

  perSystem = {config, ...}: {
    packages.default = config.packages.neovim;
  };
}
