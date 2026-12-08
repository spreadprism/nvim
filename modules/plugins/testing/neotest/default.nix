# neotest: run tests from the editor (nearest / file / project, summary tree), lazy: lze loads it
# on `:Neotest` or the first `require("neotest")` (the <leader>u keymaps). Configured from
# ./init.lua (order 1000). Needs nio (its async library), lazy too.
#
# Adapters are declared in nix, like the LSP servers (plugins/diagnostics/lsp): a language module
# (`ft/<ft>/default.nix`) adds its own,
#   neotest.adapters.neotest-golang = {
#     config.go_test_args = [ "-v" "-count=1" ];   # passed to the adapter: require(module)(config)
#     packages = [ pkgs.gotestsum ];               # put on PATH (optional)
#   };
# `<name>` is the adapter's lua module, which is also its pin (every plugin pin is named after
# its lua module), so the plugin is found by name. An adapter shipped by another plugin sets
# `plugin = null; module = "rustaceanvim.neotest";`. Lua code in `config` via
# `lib.generators.mkLuaInline`. Passed to lua as `nixInfo.info.neotest`; an adapter plugin is
# only loaded when neotest is. No adapter declared: no neotest.
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: let
    inherit (lib) types mkOption;
    pins = config.nvim-lib.neovimPlugins;
    enabled = lib.filterAttrs (_: a: a.enable) config.neotest.adapters;
    # adapters that are plugins of their own
    plugins = lib.filterAttrs (_: a: a.plugin != null) enabled;
  in {
    options.neotest.adapters = mkOption {
      default = {};
      description = "neotest adapters, by lua module name (= the name of the adapter's pin).";
      type = types.attrsOf (types.submodule ({name, ...}: {
        options = {
          enable = mkOption {
            type = types.bool;
            default = true;
            description = "Use the adapter.";
          };
          plugin = mkOption {
            type = types.nullOr types.package;
            default = pins.${name} or null;
            defaultText = lib.literalExpression "the pin named like the adapter, else null";
            description = "Plugin providing the adapter; null when another spec ships it.";
          };
          module = mkOption {
            type = types.str;
            default = name;
            description = "Lua module returning the adapter.";
          };
          config = mkOption {
            type = types.attrsOf types.anything;
            default = {};
            description = ''
              Options of the adapter: when the module is callable it is called with them
              (`require(module)(config)`). Use `lib.generators.mkLuaInline` for lua code.
            '';
          };
          packages = mkOption {
            type = types.listOf types.package;
            default = [];
            description = "Packages the adapter runs (test runners, ...), put on PATH.";
          };
        };
      }));
    };

    config = lib.mkIf (enabled != {}) {
      specs = lib.mkMerge [
        {
          neotest = {
            data = pins.neotest;
            lazy = true;
            runtimePkgs = lib.concatMap (a: a.packages) (builtins.attrValues enabled);
          };
          nio = {
            data = pins.nio;
            lazy = true;
          };
        }
        (lib.mapAttrs (_: a: {
            data = a.plugin;
            lazy = true;
          })
          plugins)
      ];
      info.neotest = {
        # specs to register with lze (loaded on `require`)
        plugins = builtins.attrNames plugins;
        adapters = lib.mapAttrsToList (_: a: {inherit (a) module config;}) enabled;
      };
      # tokyonight's highlight groups for neotest (plugins/core/ui/colorscheme/tokyonight)
      info.tokyonight.plugins.neotest = true;
      initLua.modules.${config.nvim-lib.moduleName ./.} = {};
    };
  };
}
