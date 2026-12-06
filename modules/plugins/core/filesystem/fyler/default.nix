# fyler file explorer: a start plugin, set up from ./init.lua (order 1000, registered by
# ../default.nix) so it hijacks directory buffers (`nvim <dir>`, `:e <dir>`) like netrw would;
# ./init.lua also adds the `-` / `_` keymaps.
# Every other lua file in this dir (./autocmd.lua, ./git_ignored.lua, ...) is inlined at
# order 999, sorted by name, so they all run before ./init.lua (an extension has to be
# registered before fyler's setup). They must not depend on each other.
# Only built when `filesystem = "fyler"` (see ../default.nix).
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: let
    extraLua = lib.pipe (builtins.readDir ./.) [
      (lib.filterAttrs (n: t: t == "regular" && lib.hasSuffix ".lua" n && n != "init.lua"))
      builtins.attrNames
      (map (n: ./. + "/${n}"))
    ];
  in {
    config = lib.mkIf (config.filesystem == "fyler") {
      specs.fyler.data = config.nvim-lib.neovimPlugins.fyler;
      initLua.content = lib.mkOrder 999 (lib.concatMapStrings config.nvim-lib.inlineLua extraLua);
    };
  };
}
