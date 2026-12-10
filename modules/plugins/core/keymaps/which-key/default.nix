# which-key: keymap hints popup, and what creates every keymap of this config (`wk.add`).
# Lazy: loaded first on DeferredUIEnter (its own autocmd, created before any other module's;
# lze's `event` would load it in no particular order). ./init.lua (order 210, before every
# module that maps keys) defines the `wk` global right away: `wk.add` stores its calls until which-key is set
# up, then they are all applied. Keymaps therefore only exist from DeferredUIEnter on.
# ./_meta.lua types the global for LuaLS (lazydev library on the word `wk`).
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs.which-key = {
      data = config.nvim-lib.neovimPlugins.which-key;
      lazy = true;
      # the `wk` global (./init.lua)
      lazydev.words = ["wk"];
    };
    lazydev.libraries = [
      {
        path = "${pkgs.writeTextDir "lua/meta/wk.lua" (builtins.readFile ./_meta.lua)}";
        words = ["wk"];
      }
    ];
    # no background behind the popup: tokyonight paints `WhichKeyNormal` with its sidebar
    # color, while every other float is transparent (plugins/core/ui/colorscheme)
    on_highlights.WhichKeyNormal.link = "NormalFloat";
    # `wk.add` from a workspace file is undone on unload (plugins/core/workspace)
    workspace.trackers.which-key = ./_workspace.lua;
    initLua.modules.${config.nvim-lib.moduleName ./.}.order = 210;
  };
}
