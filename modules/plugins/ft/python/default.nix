# python: ty (lsp: types), ruff (lsp: lint, its rules that overlap ty's checks off; and
# formatter) and the treesitter grammar. ./init.lua runs on FileType python (string prefix
# highlight, <localleader> keymaps, see ../default.nix). Plugins: ./venv-selector,
# ./dap-python.
{
  flake.wrappers.neovim = {pkgs, ...}: {
    runtimePkgs = with pkgs; [
      uv
    ];
    lsp.servers.ty = {
      package = pkgs.ty;
      config.settings.ty.diagnosticMode = "workspace";
    };
    lsp.servers.ruff = {
      package = pkgs.ruff;
      config.init_options.settings = {
        showSyntaxErrors = false;
        lint.ignore = [
          "F403"
          "F405"
          "F821" # undefined name (ty: unresolved-reference)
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
