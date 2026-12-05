{
  perSystem = {pkgs, ...}: {
    devShells.default = pkgs.mkShell {
      packages = [
        pkgs.tack
        pkgs.just
        # runs the working tree's neovim from <repo>/test, writing verbose logs to <repo>/nvim_dev.log
        # NVIM_DEV_VERBOSE sets the level (see :h 'verbose'), default 9: sourcing + autocommands
        (pkgs.writeShellScriptBin "nvim_dev" ''
          root=$(git rev-parse --show-toplevel)
          log="$root/nvim_dev.log"
          git -C "$root" add -A
          : > "$log" # -V appends, start each session clean
          cd "$root/test" # sandbox cwd, picks up test/.nvim.lua
          nix run "$root#neovim" -- "-V''${NVIM_DEV_VERBOSE:-9}$log" "$@"
        '')
      ];
    };
  };
}
