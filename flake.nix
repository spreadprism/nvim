{
  description = "Flake exporting a configured neovim package";
  # inputs are pinned by tack: see .tack/pins.toml (tack add / update / look)
  outputs = {self, ...} @ args: let
    inputs =
      (import ./.tack) {overrides = args.tackOverrides or {};}
      // {
        inherit self;
      };
    inherit (inputs) nixpkgs wrappers;
    forAllSystems = nixpkgs.lib.genAttrs nixpkgs.lib.platforms.all;
    module = nixpkgs.lib.modules.importApply ./module.nix inputs;
    wrapper = wrappers.lib.evalModule module;
  in
    # for demonstration purposes, we will set up all the outputs.
    {
      devShells = forAllSystems (
        system: let
          pkgs = import nixpkgs {inherit system;};
        in {
          default = pkgs.mkShell {
            packages = [
              pkgs.tack
              pkgs.just
              (pkgs.writeShellScriptBin "nvim_dev" ''
                git add -A
                nix run .#neovim -- "$@"
              '')
            ];
          };
        }
      );
      wrapperModules = {
        neovim = module;
        default = self.wrapperModules.neovim;
      };
      wrappers = {
        neovim = wrapper.config;
        default = self.wrappers.neovim;
      };
      overlays = {
        neovim = final: prev: {neovim = self.wrappers.neovim.wrap {pkgs = final;};};
        default = self.overlays.neovim;
      };
      packages = forAllSystems (
        system: let
          pkgs = import nixpkgs {inherit system;};
        in {
          neovim = self.wrappers.neovim.wrap {inherit pkgs;};
          default = self.packages.${system}.neovim;
        }
      );
      # home manager and nixos modules
      # `wrappers.neovim.enable = true`
      # You can set any of the options.
      # But that is how you enable it.
      nixosModules = {
        default = self.nixosModules.neovim;
        neovim = wrappers.lib.getInstallModule {
          name = "neovim";
          value = module;
        };
      };
      homeModules = {
        default = self.homeModules.neovim;
        # they produce generically importable modules
        neovim = self.nixosModules.neovim;
      };
    };
}
