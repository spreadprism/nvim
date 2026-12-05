# Which file explorer module is active: one of the explorer dirs next to this file.
# Each explorer gates its spec on this name, so only the picked one is built;
# its init.lua is registered here at order 1000, along with ./init.lua (shared keymaps):
#   flake.wrappers.neovim.filesystem = "oil";
#
# Features: the selected explorer implements them by setting `info.filesystem_<feature>`
# to an ex command, `%s` replaced by the (escaped) directory. ./init.lua maps a key only
# for the features the explorer sets:
#   filesystem_dir_buffer  open the directory of the current buffer   (-)
#   filesystem_dir_cwd     open the current working directory          (_)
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
      default = "oil";
      description = ''
        Name of the active file explorer module (a dir under plugins/core/filesystem).
        Only the selected explorer builds its plugin and init.lua.
      '';
    };
    config = {
      initLua.modules."${config.nvim-lib.moduleName ./.}/${config.filesystem}" = {};
      initLua.modules.${config.nvim-lib.moduleName ./.} = {};
    };
  };
}
