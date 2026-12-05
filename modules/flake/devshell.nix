{
  perSystem = {pkgs, ...}: {
    devShells.default = pkgs.mkShell {
      packages = with pkgs; [
        tack
        just
        bat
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

      # pre-commit: refresh the startup time in README.md (scripts/readme-startup).
      # The hooks dir is shared by every worktree, so the hook no-ops where the script is absent.
      shellHook = ''
        hook=$(git rev-parse --path-format=absolute --git-path hooks/pre-commit 2>/dev/null) || hook=
        if [ -n "$hook" ] && { [ ! -e "$hook" ] || grep -q 'readme-startup' "$hook"; }; then
          mkdir -p "$(dirname "$hook")"
          cat > "$hook" <<'EOF'
        #!/usr/bin/env bash
        # installed by the nvim.nix-wrapper devshell (modules/flake/devshell.nix)
        script="$(git rev-parse --show-toplevel)/scripts/readme-startup"
        [ -x "$script" ] || exit 0
        exec "$script"
        EOF
          chmod +x "$hook"
        fi
      '';
    };
  };
}
