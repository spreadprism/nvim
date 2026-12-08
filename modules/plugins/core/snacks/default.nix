# snacks.nvim: picker (files, grep, lines, marks, help, ...), vim.ui.input and image viewer.
# Lazy: lze loads it on DeferredUIEnter or the first `require("snacks...")` (the picker
# keymaps). Sets the `Snacks` global. Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs.snacks = {
      data = config.nvim-lib.neovimPlugins.snacks;
      lazy = true;
      # the picker's `files` / `grep` sources; image converts with ImageMagick
      runtimePkgs = with pkgs; [ripgrep fd imagemagick];
      lazydev.words = ["Snacks"];
    };
    # tokyonight's highlight groups for snacks (plugins/core/ui/colorscheme/tokyonight)
    info.tokyonight.plugins.snacks = true;
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
