# SchemaStore.nvim: the schemastore.org catalog as lua, for jsonls (..) and yamlls (ft/yaml).
# Lazy: loaded by `require("schemastore")` when one of those servers starts (./init.lua,
# order 1000). From nixpkgs, whose pname (`SchemaStore.nvim`) isn't the lua module: `pname`.
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs.schemastore = {
      data = pkgs.vimPlugins.SchemaStore-nvim;
      pname = "schemastore";
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
