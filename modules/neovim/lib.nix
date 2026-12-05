# Shared helpers for feature modules:
#   - `config.nvim-lib.neovimPlugins.<name>`: plugins built from pins in the tack `plugins` group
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
    # build every pin of a tack group into a plugin, keyed by pin name
    options.nvim-lib.pluginsFromGroup = lib.mkOption {
      type = lib.types.raw;
      readOnly = true;
      default = group: inputs:
        lib.pipe inputs._meta [
          (lib.filterAttrs (_: meta: meta.group or null == group))
          (builtins.mapAttrs (name: _: config.nvim-lib.mkPlugin name inputs.${name}))
        ];
    };

    options.nvim-lib.neovimPlugins = lib.mkOption {
      readOnly = true;
      type = lib.types.attrsOf wlib.types.stringable;
      default = config.nvim-lib.pluginsFromGroup "plugins" inputs;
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
