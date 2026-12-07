# tabout: <Tab> / <S-Tab> jump out of (or back into) quotes and brackets in insert mode, lazy:
# lze loads it on InsertEnter / CmdlineEnter. Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.tabout = {
      data = config.nvim-lib.neovimPlugins.tabout;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
