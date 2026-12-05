# Shared helpers for feature modules:
#   - `config.nvim-lib.neovimPlugins.<name>`: plugins built from `plugins-<name>` tack pins
#   - `runtimePkgs` on every spec: packages put on PATH while the spec is enabled
#   - `settings.cats.<spec>`: which top level specs are enabled (read by lze's `for_cat`)
{inputs, ...}: {
  flake.wrappers.neovim = {
    config,
    lib,
    wlib,
    options,
    ...
  }: {
    options.nvim-lib.pluginsFromPrefix = lib.mkOption {
      type = lib.types.raw;
      readOnly = true;
      default = prefix: inputs:
        lib.pipe inputs [
          builtins.attrNames
          (builtins.filter (lib.hasPrefix prefix))
          (map (input: let
            name = lib.removePrefix prefix input;
          in {
            inherit name;
            value = config.nvim-lib.mkPlugin name inputs.${input};
          }))
          builtins.listToAttrs
        ];
    };

    options.nvim-lib.neovimPlugins = lib.mkOption {
      readOnly = true;
      type = lib.types.attrsOf wlib.types.stringable;
      default = config.nvim-lib.pluginsFromPrefix "plugins-" inputs;
    };

    config.specMods = {...}: {
      options.runtimePkgs =
        options.runtimePkgs
        // {
          description = ''
            Packages to put on the PATH.
            If the spec is disabled, they are not included in the resulting neovim derivation.
          '';
        };
    };
    config.runtimePkgs = config.specCollect (acc: v: acc ++ (v.runtimePkgs or [])) [];

    options.settings.cats = lib.mkOption {
      readOnly = true;
      type = lib.types.attrsOf lib.types.bool;
      default = builtins.mapAttrs (_: v: v.enable) config.specs;
    };
  };
}
