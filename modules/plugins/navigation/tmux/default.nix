# vim-tmux-navigator: <C-h/j/k/l> move between neovim windows and tmux panes, lazy: lze loads
# it on DeferredUIEnter, only inside tmux (./init.lua, order 1000). Vimscript plugin, no lua
# module: the pin is named after the repo.
{
  flake.wrappers.neovim = {config, ...}: {
    specs.vim-tmux-navigator = {
      data = config.nvim-lib.neovimPlugins.vim-tmux-navigator;
      lazy = true;
      # no lua module to `require`
      lazydev.enable = false;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
