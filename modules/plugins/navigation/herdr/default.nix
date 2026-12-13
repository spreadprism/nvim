# herdr: neovim's side of herdr (the terminal workspace manager it runs in), our own lua, no
# plugin. Only inside a herdr pane (`HERDR_ENV` + `HERDR_PANE_ID`).
#   ./init.lua    order 1000: the `herdr` global, every exchange with herdr: its socket API
#                 (`herdr.request`), <C-arrows> across windows then herdr panes
#                 (`pane.focus_direction`), the pane marker herdr's own <C-arrows>
#                 (`herdr-navigator`) read, and `herdr-popupx follow` on DirChanged
#   ./_meta.lua   LuaLS types of the global (lazydev library on the word `herdr`)
# herdr-navigator and herdr-popupx come from the herdr wrapper (workbench repo), on the PATH
# herdr hands to its panes. ../context-socket serves the editor's state to them.
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    lazydev.libraries = [
      {
        path = "${pkgs.writeTextDir "lua/meta/herdr.lua" (builtins.readFile ./_meta.lua)}";
        words = ["herdr"];
      }
    ];
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
