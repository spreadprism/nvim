# hop: jump to a word / line / char by typing its hint, lazy: lze loads it on the first
# `require("hop")` (a keymap). Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.hop = {
      data = config.nvim-lib.neovimPlugins.hop;
      lazy = true;
    };
    # the hint keys in orange
    on_highlights = {
      HopNextKey = {
        fg = "orange";
        bold = true;
        underline = true;
      };
      HopNextKey1 = {
        fg = "orange";
        bold = true;
        underline = true;
      };
      HopNextKey2 = {
        fg = "orange";
        bold = true;
      };
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
