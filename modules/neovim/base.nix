# The neovim wrapper itself. Feature modules extend it by setting
# `flake.wrappers.neovim = { ... }` from their own file; the definitions merge.
{
  flake.wrappers.neovim = {
    wlib,
    lib,
    ...
  }: {
    imports = [wlib.wrapperModules.neovim];

    # Only ship the lua runtime dirs, not the nix modules.
    # Interpolated: toSource returns an attrset (outPath), which would reach lua as a table.
    settings.config_directory = let
      root = ../..;
      inherit (lib) fileset;
    in "${
      fileset.toSource {
        inherit root;
        fileset = fileset.unions (
          [(root + /init.lua)]
          ++ map (d: fileset.maybeMissing (root + "/${d}")) [
            "lua"
            "plugin"
            "ftplugin"
            "after"
          ]
        );
      }
    }";
  };
}
