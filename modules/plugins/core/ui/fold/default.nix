# Folds: nvim-origami (folds from the LSP with a treesitter fallback, a fold text with the
# number of folded lines, folds paused while searching), lazy: lze loads it on DeferredUIEnter.
# The fold options are set at startup. Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.origami = {
      data = config.nvim-lib.neovimPlugins.origami;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
