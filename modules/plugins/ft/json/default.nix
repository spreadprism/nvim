# json: jsonls (lsp, schemas from SchemaStore: ./schemastore), prettierd (conform). The
# treesitter grammar is in plugins/core/treesitter's base list.
{
  flake.wrappers.neovim = {
    lib,
    pkgs,
    ...
  }: {
    lsp.servers.jsonls = {
      package = pkgs.vscode-langservers-extracted;
      config = {
        settings.json.validate.enable = false;
        # the catalog is read when the server starts, not when the config is (at
        # `vim.lsp.enable`); `require` loads schemastore (lze `on_require`)
        before_init = lib.generators.mkLuaInline ''
          function(_, config)
            config.settings.json.schemas = require("schemastore").json.schemas()
          end
        '';
      };
    };
    format.formatters.prettierd = {
      package = pkgs.prettierd;
      filetypes = ["json" "jsonc"];
    };
  };
}
