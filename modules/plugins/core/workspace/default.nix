# workspace: project configuration from the cwd's `.nvim.lua` (at startup with `nvim --workspace`:
# the nearest one from the cwd up to `~`, its directory becoming the cwd), run by our own
# loader instead of 'exrc' (trusted through `:trust` all the same). Everything the file does is
# recorded and undone before it runs again (`:WorkspaceReload`, a global `:cd`). No plugin.
# How to write a workspace file and how to extend this module: ./SKILL.md, also the pi skill
# `neovim-workspace` (neovim/agents), with the LuaLS types of the globals under `types/`.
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
    options.workspace.dap.types = mkOption {
      default = {};
      example = lib.literalExpression ''{ rust = { class = "dap.RustConfiguration"; meta = ./_workspace_dap.lua; }; }'';
      description = ''
        LuaLS types of the workspace debug configurations, by adapter name: `dap.config("<name>",
        ...)` in a `.nvim.lua` completes the fields of `class` (declared in `meta`, extending
        `workspace.dap.Config`). The adapter's aliases (`dap.adapters.<name>.aliases`) too.
      '';
      type = types.attrsOf (types.submodule {
        options = {
          class = mkOption {
            type = types.str;
            description = "Class of a configuration of this type.";
          };
          meta = mkOption {
            type = types.path;
            description = "Lua file declaring `class` (an enricher, or a `---@meta` file).";
          };
        };
      });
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
      # the types of a `.nvim.lua`: ./_meta.lua, each `workspace.dap.types` file, and `dap.config`
      # with one overload per type and alias
      lazydev.libraries = let
        overloads = lib.concatLists (lib.mapAttrsToList (name: t:
          map (n: "---@overload fun(type: \"${n}\", configs: ${t.class}|${t.class}[])")
          ([name] ++ lib.attrByPath ["dap" "adapters" name "aliases"] [] config))
        cfg.dap.types);
        adapterNames = lib.unique (lib.concatLists (lib.mapAttrsToList (name: a: [name] ++ a.aliases)
            (lib.attrByPath ["dap" "adapters"] {} config))
          ++ builtins.attrNames cfg.dap.types);
        dapConfig = ''
          ---@meta
          -- generated (plugins/core/workspace/default.nix) from `dap.adapters` and `workspace.dap.types`

          ---@alias workspace.dap.AdapterName ${lib.concatMapStringsSep "|" (n: ''"${n}"'') adapterNames}|string

          --- Override an adapter while the workspace is loaded: a table is merged into it (into
          --- what a function adapter resolves to), a function replaces it. Aliases included
          --- (`go` / `delve`), also when the adapter is registered later.
          ---@param name workspace.dap.AdapterName
          ---@param adapter dap.ExecutableAdapter|dap.ServerAdapter|table|fun(callback: fun(adapter: dap.Adapter), config: dap.Configuration, parent?: dap.Session)
          function dap.adapter(name, adapter) end

          --- Debug configurations of the workspace, removed when the workspace file is unloaded.
          ${lib.concatStringsSep "\n" overloads}
          ---@param type string adapter name or alias
          ---@param configs workspace.dap.Config|workspace.dap.Config[]
          function dap.config(type, configs) end
        '';
        library = pkgs.runCommand "workspace-meta" {} ''
          mkdir -p $out/lua/workspace/dap
          cp ${./_meta.lua} $out/lua/workspace/meta.lua
          cp ${pkgs.writeText "dap.lua" dapConfig} $out/lua/workspace/dap.lua
          ${lib.concatStrings (lib.mapAttrsToList (name: t: ''
              cp ${t.meta} $out/lua/workspace/dap/${name}.lua
            '')
            cfg.dap.types)}
        '';
      in [
        {
          path = "${library}";
          files = [".nvim.lua"];
        }
      ];
      # the pi skill: SKILL.md + the types of the globals and an example file
      agents.skills.neovim-workspace = {
        source = ./SKILL.md;
        files =
          {
            "types/workspace.lua" = ./_meta.lua;
            "example.nvim.lua" = ../../../../test/.nvim.lua;
          }
          // lib.mapAttrs' (name: t: lib.nameValuePair "types/dap/${name}.lua" t.meta) cfg.dap.types;
      };
      initLua.modules.${config.nvim-lib.moduleName ./.} = {};
      initLua.content = lib.mkOrder 50100 (config.nvim-lib.inlineLua ./_startup.lua);
    };
  };
}
