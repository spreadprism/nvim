# typescript / javascript (+ react): vtsls (lsp), prettierd (conform), eslint_d (nvim-lint) and
# the treesitter grammars. ./actions: the source action keymaps.
{
  flake.wrappers.neovim = {pkgs, ...}: let
    filetypes = ["typescript" "javascript" "typescriptreact" "javascriptreact"];
  in {
    lsp.servers.vtsls = {
      package = pkgs.vtsls;
      config.settings = {
        typescript = {
          updateImportsOnFileMove.enabled = "always";
          inlayHints = {
            parameterNames.enabled = "literals";
            variableTypes.enabled = true;
            propertyDeclarationTypes.enabled = true;
            functionLikeReturnTypes.enabled = true;
          };
        };
        javascript.updateImportsOnFileMove.enabled = "always";
      };
    };
    format.formatters.prettierd = {
      package = pkgs.prettierd;
      inherit filetypes;
    };
    lint.linters.eslint_d = {
      package = pkgs.eslint_d;
      inherit filetypes;
    };
    treesitter.grammars = ["typescript" "tsx" "javascript" "jsdoc"];
  };
}
