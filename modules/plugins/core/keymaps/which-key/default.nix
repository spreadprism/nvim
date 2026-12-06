# which-key: keymap hints popup. A start plugin set up right after the loader (order 210),
# before the colorscheme (250) and every other plugin, so their mappings are picked up.
{
  flake.wrappers.neovim = {config, ...}: {
    specs.which-key.data = config.nvim-lib.neovimPlugins.which-key;
    initLua.modules.${config.nvim-lib.moduleName ./.}.order = 210;
  };
}
