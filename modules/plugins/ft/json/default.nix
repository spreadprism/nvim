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
      config.settings.json = {
        # evaluated when the server starts: loads schemastore (lze `on_require`)
        schemas = lib.generators.mkLuaInline ''require("schemastore").json.schemas()'';
        validate.enable = false;
      };
    };
    format.formatters.prettierd = {
      package = pkgs.prettierd;
      filetypes = ["json" "jsonc"];
    };
  };
}
