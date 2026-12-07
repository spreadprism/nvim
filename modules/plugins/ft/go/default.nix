# go: gopls (lsp), gofumpt (conform), golangci-lint (nvim-lint) and the treesitter grammars.
# golangcilint is replaced by ./_golangcilint.lua (see there). `go` itself comes from the
# project (the wrapper's PATH additions are suffixed: a devshell's tools win).
{
  flake.wrappers.neovim = {
    lib,
    pkgs,
    ...
  }: {
    lsp.servers.gopls = {
      package = pkgs.gopls;
      config.settings.gopls = {
        semanticTokens = true;
        directoryFilters = [
          "-/nix/**"
          "-.devenv/**"
          (lib.generators.mkLuaInline ''string.format("-%s/**", os.getenv("GOPATH") or vim.fs.joinpath(vim.env.HOME, "go"))'')
        ];
        "ui.inlayhint.hints" = {
          constantValues = true;
          rangeVariableTypes = true;
        };
      };
    };
    format.formatters.gofumpt = {
      package = pkgs.gofumpt;
      filetypes = ["go"];
    };
    lint.linters.golangcilint = {
      package = pkgs.golangci-lint;
      filetypes = ["go"];
      # read on each lint, never at startup
      config = lib.generators.mkLuaInline ''
        function() return dofile(${builtins.toJSON "${./_golangcilint.lua}"}) end
      '';
    };
    treesitter.grammars = ["go" "gomod" "gosum" "gowork" "gotmpl"];
  };
}
