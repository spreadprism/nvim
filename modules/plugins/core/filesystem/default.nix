# File explorer: fyler, a lazy plugin set up from ./init.lua (order 1000). lze loads it on `:Fyler` (the `-` / `_` keymaps), a `require("fyler")` or
# the first directory buffer; started on a directory (`nvim <dir>`) it is loaded right away.
# Every other lua file in this dir (./autocmd.lua, ./git_ignored.lua, ./scroll_top.lua, ...) is inlined at
# order 999, sorted by name, so they all run before ./init.lua. They must not `require` fyler
# at the top level (it is not loaded yet) and must not depend on each other.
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
    config = {
      # git status colors (oil-git's, from the old oil setup), set by the colorscheme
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
      # BUG: fyler draws its decorations (git / git_ignored symbols, inline after the name by
      # default) and the name / icon highlights as extmarks without `invalidate`. Deleting a row
      # (`dd`) does not delete its extmarks: neovim moves them onto the next row, which then shows
      # the deleted entry's symbol until the next refresh (fyler skips decoration renders once the
      # buffer changed). Patched to `invalidate = true`: a mark whose text is deleted is hidden,
      # and shown again on undo. Drop once fixed upstream.
      specs.fyler = {
        data = config.nvim-lib.neovimPlugins.fyler.overrideAttrs (old: {
          postPatch =
            (old.postPatch or "")
            + ''
              substituteInPlace lua/fyler/decorations.lua \
                --replace-fail "hl_mode = 'combine'," "hl_mode = 'combine', invalidate = true,"
              substituteInPlace lua/fyler/finder.lua \
                --replace-fail "end_col = hl.end_col, hl_mode = 'combine' }" \
                  "end_col = hl.end_col, hl_mode = 'combine', invalidate = true }"
            '';
        });
        lazy = true;
      };
      initLua.content = lib.mkOrder 999 (lib.concatMapStrings config.nvim-lib.inlineLua extraLua);
      initLua.modules.${config.nvim-lib.moduleName ./.} = {};
    };
  };
}
