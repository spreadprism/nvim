# SchemaStore.nvim: the schemastore.org catalog as lua, for jsonls (..) and yamlls (ft/yaml).
# Lazy: loaded by `require("schemastore")` when one of those servers starts (./init.lua,
# order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.schemastore = {
      data = config.nvim-lib.neovimPlugins.schemastore;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
