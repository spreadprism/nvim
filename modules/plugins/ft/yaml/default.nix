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
      config = {
        # the catalog comes from SchemaStore.nvim, not fetched by the server
        settings.yaml.schemaStore = {
          enable = false;
          url = "";
        };
        # read when the server starts, not when the config is (at `vim.lsp.enable`)
        before_init = lib.generators.mkLuaInline ''
          function(_, config)
            config.settings.yaml.schemas = require("schemastore").yaml.schemas()
          end
        '';
      };
    };
  };
}
