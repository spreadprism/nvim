# conform: formatting, lazy: lze loads it on the first BufWritePre (or `:ConformInfo`), then it
# formats every buffer on write (./init.lua, order 1000): the filetype's own formatters, or the
# LSP formatter when the filetype has none (and a client supports it), then the "*" ones
# (trim_whitespace). Formatters are declared in nix, like
# the LSP servers (plugins/diagnostics/lsp): a language module adds its own,
#   format.formatters.stylua = {
#     package = pkgs.stylua;   # put on PATH (optional: null = from the system / pure lua)
#     filetypes = [ "lua" ];   # "*": every filetype (run after the filetype's own)
#     priority = 1000;         # order among the formatters of a filetype, lower runs first
#     config = { };            # `conform.formatters.<name>` overrides, merged into conform's
#                              # definition; lua code via `lib.generators.mkLuaInline`
#   };
# `<name>` is conform's formatter name (`lua/conform/formatters/<name>.lua`); one it doesn't
# know needs `command` (or `format`) in its `config`. Passed to lua as
# `nixInfo.info.format.{by_ft,formatters}`; the packages live on the conform spec.
# A workspace file overrides them per filetype (./_workspace.lua, types in ./_meta.lua):
#   fmt.java = false                    # no formatting on save
#   fmt.java = { "java_fmt" }           # these instead (so no LSP formatting)
{
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) types mkOption;
    enabled = lib.filterAttrs (_: f: f.enable) config.format.formatters;

    # filetype -> formatter names, by priority then name
    byFt = lib.pipe enabled [
      (lib.mapAttrsToList (name: f:
        map (ft: {
          inherit ft name;
          inherit (f) priority;
        })
        f.filetypes))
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
    options.format.formatters = mkOption {
      default = {};
      description = "Formatters run by conform, by conform name (`lua/conform/formatters/<name>.lua`).";
      type = types.attrsOf (types.submodule {
        options = {
          enable = mkOption {
            type = types.bool;
            default = true;
            description = "Use the formatter.";
          };
          package = mkOption {
            # several modules may give the same package (prettierd: json and typescript)
            type = types.nullOr (types.package // {merge = lib.mergeEqualOption;});
            default = null;
            description = "Package providing the formatter's command, put on PATH.";
          };
          filetypes = mkOption {
            type = types.listOf types.str;
            default = [];
            description = ''Filetypes formatted with it; "*" for every filetype.'';
          };
          priority = mkOption {
            type = types.int;
            default = 1000;
            description = "Order among the formatters of a filetype, lower runs first.";
          };
          config = mkOption {
            type = types.attrsOf types.anything;
            default = {};
            description = ''
              `conform.formatters.<name>` overrides (merged into conform's own definition). Use
              `lib.generators.mkLuaInline` for lua code.
            '';
          };
        };
      });
    };

    config = lib.mkMerge [
      {
        # strip trailing whitespace everywhere (a lua formatter of conform: no package)
        format.formatters.trim_whitespace.filetypes = ["*"];
      }
      (lib.mkIf (enabled != {}) {
        specs.conform = {
          data = config.nvim-lib.neovimPlugins.conform;
          lazy = true;
          runtimePkgs = lib.pipe enabled [
            builtins.attrValues
            (map (f: f.package))
            (lib.filter (p: p != null))
          ];
        };
        info.format = {
          by_ft = byFt;
          formatters = lib.pipe enabled [
            (lib.mapAttrs (_: f: f.config))
            (lib.filterAttrs (_: c: c != {}))
          ];
        };
        initLua.modules.${config.nvim-lib.moduleName ./.} = {};
        # the `fmt` global of a workspace file, its types for `.nvim.lua` buffers and for
        # the agent writing one (plugins/core/workspace's pi skill)
        workspace.trackers.fmt = ./_workspace.lua;
        agents.skills.neovim-workspace.files."types/fmt.lua" = ./_meta.lua;
        lazydev.libraries = [
          {
            path = "${pkgs.runCommand "workspace-format-meta" {} ''
              mkdir -p $out/lua/workspace/format
              cp ${./_meta.lua} $out/lua/workspace/format/meta.lua
              cp ${pkgs.writeText "names.lua" ''
                ---@meta
                -- generated (plugins/core/editing/conform/default.nix) from `format.formatters`
                ---@alias workspace.format.Formatter ${lib.concatMapStringsSep "|" (n: ''"${n}"'') (builtins.attrNames enabled)}|string
              ''} $out/lua/workspace/format/names.lua
            ''}";
            files = [".nvim.lua"];
          }
        ];
      })
    ];
  };
}
