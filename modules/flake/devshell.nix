{root, ...}: {
  perSystem = {
    config,
    pkgs,
    ...
  }: {
    # the neovim package plus <repo>/nvim_dev.nix (a wrapper module) for local overrides,
    # e.g. `{ profiler = true; }`. What nvim_dev runs.
    packages.neovim-dev = let
      devModule = root + /nvim_dev.nix;
    in
      if builtins.pathExists devModule
      then config.packages.neovim.wrap devModule
      else config.packages.neovim;

    devShells.default = let
      # runs the working tree's neovim (with <repo>/nvim_dev.nix applied) from <repo>/test.
      # NVIM_DEV_VERBOSE=<level> (see :h 'verbose', 9 = sourcing + autocommands) writes a verbose
      # log to <repo>/nvim_dev.log. Off by default: with `cmdheight=0` every logged autocommand
      # blanks the statusline row until the next forced redraw.
      nvim_dev = pkgs.writeShellScriptBin "nvim_dev" ''
        root=$(git rev-parse --show-toplevel)
        log="$root/nvim_dev.log"
        git -C "$root" add -A
        verbose=()
        if [ "''${NVIM_DEV_VERBOSE:-0}" -gt 0 ]; then
          : > "$log" # -V appends, start each session clean
          verbose=("-V$NVIM_DEV_VERBOSE$log")
        fi
        # drop env leaked from a parent neovim (e.g. run from its :terminal),
        # otherwise its VIMINIT / VIMRUNTIME are used instead of ours
        unset VIMINIT VIMRUNTIME VIM MYVIMRC NVIM NVIM_SYSTEM_RPLUGIN_MANIFEST NVIM_WRAPPER_PATH_NIX
        nix run "$root#neovim-dev" -- "''${verbose[@]}" "$@"
      '';
      # nvim_dev recording a profile from the start (modules/plugins/dev/profile): stop and
      # export it with <leader>=p. Needs `profiler = true` in <repo>/nvim_dev.nix.
      nvim_dev_profile = pkgs.writeShellScriptBin "nvim_dev_profile" ''
        NVIM_PROFILE=start exec ${nvim_dev}/bin/nvim_dev "$@"
      '';
      # gooseman's fake servers (from its pin's tests/), the targets of test/http/*.http
      # (modules/plugins/ft/http/gooseman): `just serve` runs both.
      gooseman = config.packages.neovim.configuration.nvim-lib.neovimPlugins.gooseman;
      # HTTP echo on 127.0.0.1:[port] (8080): auth routes, /login, /jwt, /image, /events
      gooseman_http_server = pkgs.writeShellScriptBin "gooseman_http_server" ''
        exec ${pkgs.python3}/bin/python3 ${gooseman}/tests/echo_server.py "$@"
      '';
      # gRPC on [addr] (localhost:50051): health service + reflection, bearer auth on calls
      gooseman_grpc_server = pkgs.buildGoModule {
        pname = "gooseman_grpc_server";
        version = "0";
        src = "${gooseman}/tests/grpc_server";
        # bump with the pin: rebuild, take the `got:` hash
        vendorHash = "sha256-jGbhP0FEeTPLIK0fAJX3t4nlidYHfxzzb+MgtPC3SqM=";
        postInstall = "mv $out/bin/grpc_server $out/bin/gooseman_grpc_server";
      };
    in
      pkgs.mkShell {
        packages = with pkgs; [
          tack
          just
          bat
          nvim_dev
          nvim_dev_profile
          gooseman_http_server
          gooseman_grpc_server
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
