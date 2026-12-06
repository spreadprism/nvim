# lazydev: LuaLS workspace libraries, loaded by lze on the first lua
# buffer (./init.lua, order 1000). Every plugin spec is a library, added to the workspace only
# when a buffer triggers it, passed to lua as `nixInfo.info.lazydev.library`.
# Off in a project with a .luarc.json (this repo: `just luarc`), unless `vim.g.lazydev_enabled`
# says otherwise.
#
# Each spec gets a `lazydev` option (all lists, lua patterns for `words`):
#   specs.<name>.lazydev = {
#     enable = true;   # false: never a library
#     mods = [ ];      # `require` / `---@module` names, on top of the pin name (always there:
#                      # pin name = lua module name, see AGENTS.md "Pins")
#     words = [ ];     # words in the buffer, e.g. a global the plugin sets: [ "wk" ]
#     files = [ ];     # file names, e.g. [ "xmake.lua" ]
#   };
# A sub-spec of a list spec takes the same option: `{ name = "dep"; data = ...; lazydev.words = [ ]; }`.
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: let
    inherit (lib) types mkOption;
    strings = description:
      mkOption {
        type = types.listOf types.str;
        default = [];
        inherit description;
      };
  in {
    config = {
      specMods = {...}: {
        options.lazydev = {
          enable = mkOption {
            type = types.bool;
            default = true;
            description = "Offer this plugin to lazydev as a workspace library.";
          };
          mods = strings "Extra module names triggering the library (`require`, `---@module`); the pin name always does.";
          words = strings "Lua patterns: a match in the buffer triggers the library.";
          files = strings "File names triggering the library.";
        };
      };

      # every enabled plugin, sub-specs included; the spec's pin name is `data.pname`
      info.lazydev.library = config.specCollect (
        acc: spec: let
          name = spec.data.pname or null;
          ld = spec.lazydev or {};
        in
          if spec.data or null == null || !(spec.enable or false) || !(ld.enable or true) || name == null
          then acc
          else
            acc
            ++ [
              {
                path = "${spec.data}";
                mods = lib.unique ([name] ++ ld.mods or []);
                words = ld.words or [];
                files = ld.files or [];
              }
            ]
      ) [];

      specs.lazydev = {
        data = config.nvim-lib.neovimPlugins.lazydev;
        lazy = true;
      };
      initLua.modules.${config.nvim-lib.moduleName ./.} = {};
    };
  };
}
