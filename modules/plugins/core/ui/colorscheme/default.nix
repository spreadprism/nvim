# Which colorscheme module is active: one of the scheme dirs next to this file.
# Each scheme gates its spec and init.lua on this name, so only the picked one is built:
#   flake.wrappers.neovim.colorscheme = "tokyonight";
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: let
    # every subdir here is a scheme module, named after its dir
    schemes = lib.pipe (builtins.readDir ./.) [
      (lib.filterAttrs (_: t: t == "directory"))
      builtins.attrNames
    ];
  in {
    options.colorscheme = lib.mkOption {
      type = lib.types.enum schemes;
      default = "tokyonight";
      description = ''
        Name of the active colorscheme module (a dir under plugins/core/colorscheme).
        Only the selected scheme builds its plugin and init.lua.
      '';
    };
    config = {
      initLua.modules."${config.nvim-lib.moduleName ./.}/${config.colorscheme}".order = 300;
    };
  };
}
