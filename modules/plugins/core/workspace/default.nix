# workspace: project configuration from the cwd's `.nvim.lua` (at startup with `nvim --workspace`:
# the nearest one from the cwd up to `~`, its directory becoming the cwd), run by our own
# loader instead of 'exrc' (trusted through `:trust` all the same). Everything the file does is
# recorded and undone before it runs again (`:WorkspaceReload`, a global `:cd`). No plugin.
# Design and decisions: ./PLAN.md.
#   ./init.lua       order 1000: the `workspace` global (`root`, `file`, `reload`), the triggers,
#                    <leader>ww (open it), <localleader>r / t / u in a `.nvim.lua` buffer
#   ./_startup.lua   order 50100, after the lze flush: runs the workspace file of the cwd
#   ./_core.lua      journal + loader, read from the store when a workspace file has to be run
#   ./_tracker_*.lua one per kind of side effect, read by the core
#   ./_health.lua    `:checkhealth workspace`: state + self-test
#   ./_meta.lua      LuaLS types of `workspace` / `lsp` / `dap.config` for `.nvim.lua` buffers
#
# A tracker records one kind of side effect and knows how to undo it. The module that owns a
# feature declares its own (plugins/diagnostics/lsp, plugins/debugging/dap, which-key):
#   workspace.trackers.<name> = ./_workspace.lua;    # returns `function(ws) ... end`
# Defaults of the workspace debug configurations (`dap.config("<type>", ...)`), per adapter:
#   workspace.dap.enrichers.<type> = ./_workspace_dap.lua;   # `function(config, root)`
{
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) types mkOption;
    cfg = config.workspace;
  in {
    options.workspace.trackers = mkOption {
      type = types.attrsOf types.path;
      default = {};
      example = lib.literalExpression "{ lsp = ./_workspace.lua; }";
      description = ''
        Workspace trackers by name: lua files returning `function(ws)`, which record one kind of
        side effect of the workspace file and undo it on unload (`ws`: ./_core.lua).
      '';
    };
    options.workspace.dap.enrichers = mkOption {
      type = types.attrsOf types.path;
      default = {};
      example = lib.literalExpression "{ go = ./_workspace_dap.lua; }";
      description = ''
        Defaults of the workspace debug configurations, by adapter name (`dap.adapters`): lua
        files returning `function(config, root)` -> a configuration or a list of them.
      '';
    };

    config = {
      workspace.trackers = {
        autocmd = ./_tracker_autocmd.lua;
        keymap = ./_tracker_keymap.lua;
        options = ./_tracker_options.lua;
        usercmd = ./_tracker_usercmd.lua;
      };
      info.workspace = {
        core = "${./_core.lua}";
        trackers = lib.mapAttrsToList (name: path: {
          inherit name;
          path = "${path}";
        })
        cfg.trackers;
        enrichers = lib.mapAttrs (_: path: "${path}") cfg.dap.enrichers;
      };
      configFiles."lua/workspace/health.lua" = ./_health.lua;
      # `nvim --workspace`: nvim rejects unknown flags, so the wrapper turns it into a `vim.g`
      # (not an env var: a nvim started from `:terminal` would inherit it). Not after `--`.
      runShell = [
        {
          name = "WORKSPACE_FLAG";
          data = ''
            _ws_args=() _ws_end=
            for _ws_arg in "$@"; do
              if [ -z "$_ws_end" ] && [ "$_ws_arg" = --workspace ]; then
                _ws_args+=(--cmd 'let g:workspace_search_up = v:true')
              else
                [ "$_ws_arg" = -- ] && _ws_end=1
                _ws_args+=("$_ws_arg")
              fi
            done
            set -- "''${_ws_args[@]}"
            unset _ws_args _ws_end _ws_arg
          '';
        }
      ];
      lazydev.libraries = [
        {
          path = "${pkgs.writeTextDir "lua/workspace/meta.lua" (builtins.readFile ./_meta.lua)}";
          files = [".nvim.lua"];
        }
      ];
      initLua.modules.${config.nvim-lib.moduleName ./.} = {};
      initLua.content = lib.mkOrder 50100 (config.nvim-lib.inlineLua ./_startup.lua);
    };
  };
}
