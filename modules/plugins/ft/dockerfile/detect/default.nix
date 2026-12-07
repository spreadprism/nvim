# compose files detection (./init.lua, order 1000; the rules are added on DeferredUIEnter):
# `yaml.docker-compose`, the filetype the compose language service attaches to (still yaml for
# yamlls and treesitter). Neovim has none.
{
  flake.wrappers.neovim = {config, ...}: {
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
