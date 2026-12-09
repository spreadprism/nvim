# trouble: list of diagnostics (and other lists) in a window, lazy: lze loads it on `:Trouble`
# (the <M-d> / <M-D> keymaps). Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.trouble = {
      data = config.nvim-lib.neovimPlugins.trouble;
      lazy = true;
    };
    # the colorscheme's trouble groups, on a transparent background
    on_highlights.TroubleNormal.bg = "NONE";
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
