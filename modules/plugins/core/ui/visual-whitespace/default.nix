# visual-whitespace: shows spaces / tabs / nbsp (the 'listchars' glyphs) inside the visual
# selection only, lazy: lze loads it on DeferredUIEnter. No setup: its plugin/ file starts it
# with the defaults. Its `VisualNonText` group is only set when undefined (`default = true`), so
# the colorscheme's (below) wins. Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.visual-whitespace = {
      data = config.nvim-lib.neovimPlugins.visual-whitespace;
      lazy = true;
    };
    # the old config's colors: comment fg on the selection bg
    on_highlights.VisualNonText = {
      fg = "comment";
      bg = "bg_visual";
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
