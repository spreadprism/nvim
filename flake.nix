{
  description = "Dendritic neovim config built with nix-wrapper-modules";
  # inputs are pinned by tack: see .tack/pins.toml (tack add / update / look)
  # every .nix file under ./modules is a flake-parts module, auto-imported by import-tree
  outputs = args: let
    # flake-parts reads `self.inputs` for `inputs'`, so expose the tack pins there too
    self = args.self // {inherit inputs;};
    inputs =
      (import ./.tack) {overrides = args.tackOverrides or {};}
      // {
        inherit self;
      };
  in
    inputs.flake-parts.lib.mkFlake {inherit inputs;} (inputs.import-tree ./modules);
}
