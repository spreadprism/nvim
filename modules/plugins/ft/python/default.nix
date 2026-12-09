# python: basedpyright (lsp: types), ruff (lsp: lint, its rules that overlap basedpyright's
# checks off; and formatter) and the treesitter grammar. ./init.lua runs on FileType python
# (string prefix highlight, <localleader> keymaps, see ../default.nix). Plugins: ./venv-selector,
# ./dap-python.
{
  flake.wrappers.neovim = {pkgs, ...}: {
    lsp.servers.basedpyright = {
      package = pkgs.basedpyright;
      config.settings.basedpyright.analysis = {
        autoFormatStrings = true;
        diagnosticMode = "workspace";
      };
    };
    lsp.servers.ruff = {
      package = pkgs.ruff;
      config.init_options.settings = {
        showSyntaxErrors = false;
        lint.ignore = [
          "F403"
          "F405"
          "F401" # unused import (basedpyright reportUnusedImport)
          "F841" # unused variable (reportUnusedVariable)
          "F842" # unused annotation (annotated but never used)
          "F811" # redefinition (reportRedeclaration / reportDuplicateImport)
          "F821" # undefined name (reportUndefinedVariable)
          "F822" # undefined name in __all__ (reportUnsupportedDunderAll)
          "B018" # useless expression (reportUnusedExpression)
        ];
      };
    };
    format.formatters.ruff_format = {
      package = pkgs.ruff;
      filetypes = ["python"];
    };
    treesitter.grammars = ["python"];
  };
}
