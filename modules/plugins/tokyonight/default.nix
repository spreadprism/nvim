# tokyonight colorscheme: a start plugin (a colorscheme can't be lazy), configured from ./init.lua.
{
  flake.wrappers.neovim = {config, ...}: {
    specs.tokyonight = config.nvim-lib.neovimPlugins.tokyonight;
    # first plugin after the loader (nixInfo 100, lze 200), so everything after sees the colors
    initLua.modules.${config.nvim-lib.moduleName ./.}.order = 300;
  };
}
