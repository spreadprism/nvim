# nvim-dap: debugger client, lazy: lze loads it on the first `require("dap")` (the <F5>,
# <leader>d keymaps). Signs, keymaps and the configuration picker order in ./init.lua
# (order 1000). UI: ../dapui, ../virtual-text.
#
# Adapters are declared in nix, like the LSP servers (plugins/diagnostics/lsp): a language
# module (`ft/<ft>/default.nix`) adds its own,
#   dap.adapters.go = {
#     aliases = [ "delve" ];        # other names for the same adapter
#     packages = [ pkgs.delve ];    # put on PATH
#     config = { type = "server"; ... };   # `dap.adapters.<name>`: a table, or a lua function
#                                          # (`lib.generators.mkLuaInline "function(cb, config) ... end"`)
#   };
# Passed to lua as `nixInfo.info.dap.adapters`, applied when dap loads. Other modules hook the
# load with `User DapSetup` (fired at the end of dap's setup).
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: let
    inherit (lib) types mkOption;
    enabled = lib.filterAttrs (_: a: a.enable) config.dap.adapters;
  in {
    options.dap.adapters = mkOption {
      default = {};
      description = "Debug adapters, by nvim-dap adapter name (the `type` of a configuration).";
      type = types.attrsOf (types.submodule {
        options = {
          enable = mkOption {
            type = types.bool;
            default = true;
            description = "Register the adapter.";
          };
          config = mkOption {
            type = types.attrsOf types.anything;
            description = ''
              The adapter (`dap.adapters.<name>`): a table, or a lua function through
              `lib.generators.mkLuaInline`.
            '';
          };
          aliases = mkOption {
            type = types.listOf types.str;
            default = [];
            description = "Other adapter names registered with the same definition.";
          };
          packages = mkOption {
            type = types.listOf types.package;
            default = [];
            description = "Packages the adapter runs (the debugger), put on PATH.";
          };
        };
      });
    };

    config = {
      specs.dap = {
        data = config.nvim-lib.neovimPlugins.dap;
        lazy = true;
        runtimePkgs = lib.concatMap (a: a.packages) (builtins.attrValues enabled);
        lazydev.words = ["dap"];
      };
      info.dap.adapters = lib.mapAttrs (_: a: {inherit (a) config aliases;}) enabled;
      # the `dap` global of a workspace file, `dap.config` (plugins/core/workspace)
      workspace.trackers.dap = ./_workspace.lua;
      # the line the debugger is stopped on
      on_highlights = {
        DapStoppedSign.fg = "green";
        DapStoppedLine.bg = "diff.add"; # green tint, distinct from CursorLine
      };
      initLua.modules.${config.nvim-lib.moduleName ./.} = {};
    };
  };
}
