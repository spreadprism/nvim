# heirline: statusline / winbar / statuscolumn framework, a lazy plugin loaded by lze on UIEnter.
# One dir per bar: ./<bar>/components/*.lua each set `heirline.components.<name>`, and
# ./<bar>/init.lua builds `heirline.bars.<bar>` from them. Every lua file in this dir
# (recursively) except ./init.lua is inlined in one chunk at order 900:
#   ./globals.lua          first, creates the `heirline` global (`.components`, `.bars`)
#   **/components/*.lua    then every component, of any bar
#   everything else        then ./events.lua and the bars (./<bar>/init.lua)
# (sorted by path inside each group). ./init.lua runs last (order 1000) and hands
# `heirline.bars` to heirline's setup.
# ./_meta.lua types the global for LuaLS (lazydev library on the word `heirline`).
{
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: let
    luaFiles = lib.pipe (lib.filesystem.listFilesRecursive ./.) [
      (builtins.filter (p: lib.hasSuffix ".lua" (toString p) && p != ./init.lua && p != ./globals.lua && p != ./_meta.lua))
      (builtins.sort (a: b: toString a < toString b))
    ];
    isComponent = p: baseNameOf (dirOf p) == "components";
    parts = lib.partition isComponent luaFiles;
  in {
    # no background behind the winbar (tokyonight links it to StatusLine, which has one),
    # applied by the colorscheme (plugins/core/ui/colorscheme)
    on_highlights = {
      WinBar.bg = "NONE";
      WinBarNC.bg = "NONE";
    };
    specs.heirline = {
      data = config.nvim-lib.neovimPlugins.heirline;
      lazy = true;
      # the `heirline` global (./globals.lua): `Bar` extends heirline's `StatusLine`
      lazydev.words = ["heirline"];
    };
    lazydev.libraries = [
      {
        path = "${pkgs.writeTextDir "lua/meta/heirline.lua" (builtins.readFile ./_meta.lua)}";
        words = ["heirline"];
      }
    ];
    initLua.content = lib.mkOrder 900 (
      lib.concatMapStrings config.nvim-lib.inlineLua ([./globals.lua] ++ parts.right ++ parts.wrong)
    );
    initLua.modules.${config.nvim-lib.moduleName ./.}.order = 1000;
  };
}
