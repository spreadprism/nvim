# File templates: LuaSnip snippets expanded into empty files on BufEnter (./init.lua,
# order 1000). Each lua file of ./files returns a `template.Entry[]`; the dir is passed to lua
# as `nixInfo.info.luasnip.templates`. LuaSnip is only loaded once a template matches.
{
  flake.wrappers.neovim = {config, ...}: {
    info.luasnip.templates = "${./files}";
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
