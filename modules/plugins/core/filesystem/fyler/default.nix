# fyler file explorer: a lazy plugin, set up from ./init.lua (order 1000, registered by
# ../default.nix). lze loads it on `:Fyler` (the `-` / `_` keymaps), a `require("fyler")` or
# the first directory buffer; started on a directory (`nvim <dir>`) it is loaded right away.
# Every other lua file in this dir (./autocmd.lua, ./git_ignored.lua, ./scroll_top.lua, ...) is inlined at
# order 999, sorted by name, so they all run before ./init.lua. They must not `require` fyler
# at the top level (it is not loaded yet) and must not depend on each other.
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
      # git status colors, same as oil-git's (../oil/init.lua), set by the colorscheme
      # (plugins/core/ui/colorscheme): fyler only defines its own as defaults, so these win
      on_highlights = {
        FylerGitStaged.fg = "#9ece6a";
        FylerGitModified.fg = "#e0af68";
        FylerGitRenamed.fg = "#cba6f7";
        FylerGitUntracked.fg = "#7aa2f7";
        FylerGitIgnored.fg = "#565F89";
        FylerGitDeleted.fg = "#f7768e";
        FylerGitConflict.fg = "#f7768e";
      };
      specs.fyler = {
        data = config.nvim-lib.neovimPlugins.fyler;
        lazy = true;
      };
      initLua.content = lib.mkOrder 999 (lib.concatMapStrings config.nvim-lib.inlineLua extraLua);
    };
  };
}
