{
  perSystem = {pkgs, ...}: {
    devShells.default = pkgs.mkShell {
      packages = [
        pkgs.tack
        pkgs.just
        (pkgs.writeShellScriptBin "nvim_dev" ''
          git add -A
          nix run .#neovim -- "$@"
        '')
      ];
    };
  };
}
