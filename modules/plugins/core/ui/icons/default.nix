# Which icon provider module is active: one of the provider dirs next to this file.
# Each provider gates its spec on this name, so only the picked one is built;
# its init.lua is registered here at order 300 (after the colorscheme at 250, which clears
# every highlight and would make the provider define its groups twice; before the plugins
# that draw icons):
#   flake.wrappers.neovim.icons = "devicon";
#
# Custom icons are plain nix data (./_*.nix, `_` so import-tree skips them) passed to lua
# as `nixInfo.info.icons.<table>`, extendable from any module (`info.icons.extension.foo = {...}`):
#   extension  icon per file extension          { icon, color, name }
#   filename   icon per exact file name         { icon, color, name }
#   filetype   filetype -> icon name of an existing icon
#   pattern    [ lua pattern, extension ] pairs, first match wins (checked for every file)
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: let
    # every subdir here is a provider module, named after its dir
    providers = lib.pipe (builtins.readDir ./.) [
      (lib.filterAttrs (_: t: t == "directory"))
      builtins.attrNames
    ];
    extension = import ./_extension.nix;
  in {
    options.icons = lib.mkOption {
      type = lib.types.enum providers;
      default = "devicon";
      description = ''
        Name of the active icon provider module (a dir under plugins/core/icons).
        Only the selected provider builds its plugin and init.lua.
      '';
    };
    config = {
      info.icons = {
        inherit extension;
        filename =
          import ./_filename.nix
          // {
            ".envrc" = extension.env // {name = "envrc";};
          };
        filetype = import ./_filetype.nix;
        pattern = import ./_pattern.nix;
      };
      initLua.modules."${config.nvim-lib.moduleName ./.}/${config.icons}".order = 300;
    };
  };
}
