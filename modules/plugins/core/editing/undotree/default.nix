# undotree: jiaoshijie/undotree (the old config's), lazy: lze loads it on the first
# `require("undotree")` (<M-u>). Configured from ./init.lua (order 1000). Its colors come with
# it: `syntax/undotree.lua` + `Undotree*` groups linked to standard ones (`plugin/undotree.lua`).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.undotree = {
      data = config.nvim-lib.neovimPlugins.undotree;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
