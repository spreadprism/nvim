# helm filetype detection (./init.lua, order 1000; the rules are added on DeferredUIEnter):
# templates of a chart are `helm`, its values files `yaml.helm-values` (the filetypes helm_ls
# attaches to). Neovim has none.
{
  flake.wrappers.neovim = {config, ...}: {
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
