# nvim-puppeteer: turns a string into an f-string / template string / lua format string as
# soon as it holds a placeholder (python, lua, js / ts and their frameworks). Lazy: lze loads it
# on the FileType of one of those; its `plugin/` file only sets up a FileType autocmd, no setup.
# ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.puppeteer = {
      data = config.nvim-lib.neovimPlugins.puppeteer;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
