# nvim-lint: linters run on write, from the project root, lazy: lze loads it on the first write
# (./init.lua, order 1000). Linters are declared in nix, like the LSP servers
# (plugins/diagnostics/lsp) and the formatters (plugins/core/editing/conform):
#   lint.linters.selene = {
#     package = pkgs.selene;   # put on PATH (optional: null = from the system)
#     filetypes = [ "lua" ];   # "*": every filetype (run on top of the filetype's own)
#     priority = 1000;         # order among the linters of a filetype, lower runs first
#     config = { };            # fields merged into nvim-lint's definition of the linter
#                              # (`args`, `env`, ...); lua code via `lib.generators.mkLuaInline`
#   };
# A `config` that is a lua function (`mkLuaInline "function() ... end"`, returning a
# `lint.Linter`) replaces nvim-lint's definition instead (see ft/go).
# `<name>` is nvim-lint's linter name (`lua/lint/linters/<name>.lua`); one it doesn't know needs
# a full definition in its `config` (`cmd`, `parser`, ...). Passed to lua as
# `nixInfo.info.lint.{by_ft,linters}`; the packages live on the lint spec. No linter: no plugin.
# A workspace file overrides them per filetype (./_workspace.lua, types in ./_meta.lua):
#   lint.java = false                  # no linting on write
#   lint.java = { "checkstyle" }       # these instead
{
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) types mkOption;
    enabled = lib.filterAttrs (_: l: l.enable) config.lint.linters;

    # filetype -> linter names, by priority then name
    byFt = lib.pipe enabled [
      (lib.mapAttrsToList (name: l:
        map (ft: {
          inherit ft name;
          inherit (l) priority;
        })
        l.filetypes))
      lib.flatten
      (lib.groupBy (e: e.ft))
      (lib.mapAttrs (_: es:
        map (e: e.name) (lib.sort (a: b:
          if a.priority == b.priority
          then a.name < b.name
          else a.priority < b.priority)
        es)))
    ];
  in {
    options.lint.linters = mkOption {
      default = {};
      description = "Linters run by nvim-lint, by nvim-lint name (`lua/lint/linters/<name>.lua`).";
      type = types.attrsOf (types.submodule {
        options = {
          enable = mkOption {
            type = types.bool;
            default = true;
            description = "Use the linter.";
          };
          package = mkOption {
            # several modules may give the same package (prettierd: json and typescript)
            type = types.nullOr (types.package // {merge = lib.mergeEqualOption;});
            default = null;
            description = "Package providing the linter's command, put on PATH.";
          };
          filetypes = mkOption {
            type = types.listOf types.str;
            default = [];
            description = ''Filetypes linted with it; "*" for every filetype.'';
          };
          priority = mkOption {
            type = types.int;
            default = 1000;
            description = "Order among the linters of a filetype, lower runs first.";
          };
          config = mkOption {
            type = types.attrsOf types.anything;
            default = {};
            description = ''
              Fields merged into nvim-lint's definition of the linter (a full `lint.Linter` for one
              it doesn't know). Use `lib.generators.mkLuaInline` for lua code.
            '';
          };
        };
      });
    };

    config = lib.mkIf (enabled != {}) {
      specs.lint = {
        data = config.nvim-lib.neovimPlugins.lint;
        lazy = true;
        runtimePkgs = lib.pipe enabled [
          builtins.attrValues
          (map (l: l.package))
          (lib.filter (p: p != null))
        ];
      };
      info.lint = {
        by_ft = byFt;
        linters = lib.pipe enabled [
          (lib.mapAttrs (_: l: l.config))
          (lib.filterAttrs (_: c: c != {}))
        ];
      };
      initLua.modules.${config.nvim-lib.moduleName ./.} = {};
      # the `lint` global of a workspace file, its types for `.nvim.lua` buffers and for the
      # agent writing one (plugins/core/workspace's pi skill)
      workspace.trackers.lint = ./_workspace.lua;
      agents.skills.neovim-workspace.files."types/lint.lua" = ./_meta.lua;
      lazydev.libraries = [
        {
          path = "${pkgs.runCommand "workspace-lint-meta" {} ''
            mkdir -p $out/lua/workspace/lint
            cp ${./_meta.lua} $out/lua/workspace/lint/meta.lua
            cp ${pkgs.writeText "names.lua" ''
              ---@meta
              -- generated (plugins/diagnostics/lint/default.nix) from `lint.linters`
              ---@alias workspace.lint.Linter ${lib.concatMapStringsSep "|" (n: ''"${n}"'') (builtins.attrNames enabled)}|string
            ''} $out/lua/workspace/lint/names.lua
          ''}";
          files = [".nvim.lua"];
        }
      ];
    };
  };
}
