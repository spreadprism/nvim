# noice: cmdline, messages, notifications and LSP progress UI, lazy: lze loads it on
# DeferredUIEnter. Needs nui (its window library), loaded on `require`. Without a notifier
# backend (snacks' notifier is off, no nvim-notify) notifications use noice's "mini" view,
# bottom right. Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.noice = {
      data = config.nvim-lib.neovimPlugins.noice;
      lazy = true;
    };
    specs.nui = {
      data = config.nvim-lib.neovimPlugins.nui;
      lazy = true;
    };
    # tokyonight's highlight groups for noice (plugins/core/ui/colorscheme/tokyonight)
    info.tokyonight.plugins.noice = true;
    # the search count / virtual text shown at the end of the line
    on_highlights.NoiceVirtualText = {
      fg = "purple";
      bg = "bg_highlight";
      bold = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
