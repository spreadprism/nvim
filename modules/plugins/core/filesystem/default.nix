# Which file explorer module is active: one of the explorer dirs next to this file.
# Each explorer gates its spec on this name, so only the picked one is built;
# its init.lua is registered here at order 1000:
#   flake.wrappers.neovim.filesystem = "oil";
#
# Every explorer's init.lua sets up the plugin and adds the same keymaps with `wk.add`:
#   -   open the directory of the current buffer
#   _   open the current working directory
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: let
    # every subdir here is an explorer module, named after its dir
    explorers = lib.pipe (builtins.readDir ./.) [
      (lib.filterAttrs (_: t: t == "directory"))
      builtins.attrNames
    ];
  in {
    options.filesystem = lib.mkOption {
      type = lib.types.enum explorers;
      default = "fyler";
      description = ''
        Name of the active file explorer module (a dir under plugins/core/filesystem).
        Only the selected explorer builds its plugin and init.lua.
      '';
    };
    config = {
      initLua.modules."${config.nvim-lib.moduleName ./.}/${config.filesystem}" = {};
    };
  };
}
