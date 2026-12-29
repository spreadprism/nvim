# IntelliJ's language server for java / kotlin (JetBrains' `intellij-server`), as a plain LSP:
# `lsp.servers.intellij`, its config `lsp/intellij.lua` = ./_lsp.lua (no nvim-lspconfig entry, no
# plugin). That file is how intellij-lsp.nvim talks to the server, minus its UI: the launch through
# `lsp-router` with the EULA hash, the build root, init options, inlay hint settings and the
# document version fix. Started by `vim.lsp.enable` on a java / kotlin buffer.
# Debugging: the same server is the debug adapter, `dap.adapters.java` (./_dap.lua; aliases kotlin,
# intellij_jvm): it builds the module and runs the main class under the debugger. Workspace
# configurations: `dap.config("java", { name = "app", file = "src/main/java/.../App.java" })`
# (./_workspace_dap.lua: defaults, `file` resolved against the root; `dap.JavaConfiguration`).
# The bundle is built by nix (./_server.nix, version from the intellij-lsp pin); it and the JDK for
# projects without their own reach lua as `nixInfo.info.intellij_lsp`.
#
#   intellij_lsp.region = "europe";                                        # consent, default americas
#   intellij_lsp.license.token_file = config.sops.secrets.intellij.path;   # optional
#
# The license key is read when the config loads (never in the store) and given to the server
# only, as `INTELLIJ_SERVER_LICENSE`. Without it the server looks for a license itself (Toolbox
# login, license server, key file) and refuses requests when it finds none.
{inputs, ...}: {
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) types mkOption;
    cfg = config.intellij_lsp;
    server = pkgs.callPackage ./_server.nix {src = inputs.intellij-lsp;};
  in {
    options.intellij_lsp = {
      region = mkOption {
        type = types.enum ["europe" "africa" "americas" "apac" "china" "middle_east" "oceania"];
        default = "americas";
        description = "Region consent (`INTELLIJ_REGION`); the server rejects an unknown one.";
      };
      license.token_file = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = ''
          File holding the IntelliJ license key (e.g. a sops secret's `path`), read when the LSP
          config loads and passed to the server as `INTELLIJ_SERVER_LICENSE`: the key never enters
          the nix store.
        '';
      };
    };

    # Linux only: the bundle is packaged from JetBrains' Linux archives (_server.nix);
    # their macOS one is a .sit, not packaged yet. Elsewhere no server, and nothing
    # of the package is evaluated
    config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      lsp.servers.intellij = {};
      configFiles."lsp/intellij.lua" = ./_lsp.lua;
      dap.adapters.java = {
        aliases = ["kotlin" "intellij_jvm"];
        # read when a session starts, never at startup
        config = lib.generators.mkLuaInline ''
          function(...) return dofile(${builtins.toJSON "${./_dap.lua}"})(...) end
        '';
      };
      # defaults of `dap.config("java", ...)` in a workspace file (plugins/core/workspace), and the
      # class it completes
      workspace.dap.enrichers.java = ./_workspace_dap.lua;
      workspace.dap.types.java = {
        class = "dap.JavaConfiguration";
        meta = ./_workspace_dap.lua;
      };
      info.intellij_lsp =
        {
          server = "${server}";
          default_sdk = pkgs.jdk.home;
          inherit (cfg) region;
        }
        // lib.optionalAttrs (cfg.license.token_file != null) {
          license_token_file = cfg.license.token_file;
        };
    };
  };
}
