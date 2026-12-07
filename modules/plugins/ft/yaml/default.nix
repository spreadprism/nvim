# yaml: yaml-language-server (lsp, schemas from SchemaStore: ft/json/schemastore). The
# treesitter grammar is in plugins/core/treesitter's base list.
{
  flake.wrappers.neovim = {
    lib,
    pkgs,
    ...
  }: {
    lsp.servers.yamlls = {
      package = pkgs.yaml-language-server;
      config.settings.yaml = {
        # the catalog comes from SchemaStore.nvim, not fetched by the server
        schemaStore = {
          enable = false;
          url = "";
        };
        schemas = lib.generators.mkLuaInline ''require("schemastore").yaml.schemas()'';
      };
    };
  };
}
