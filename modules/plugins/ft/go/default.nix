# go: gopls (lsp), gofumpt (conform), golangci-lint (nvim-lint), neotest-golang (neotest),
# delve (dap, ./_delve.lua) and the treesitter grammars.
# golangcilint is replaced by ./_golangcilint.lua (see there). `go` itself comes from the
# project; nixpkgs' go is only a fallback (the wrapper's PATH additions are suffixed: a
# devshell's tools win), without it lspconfig's gopls `root_dir` (`go env`) throws.
{
  flake.wrappers.neovim = {
    lib,
    pkgs,
    ...
  }: {
    # fallback toolchain, after the project's on PATH
    specs.go-toolchain = {
      data = null;
      runtimePkgs = [pkgs.go];
    };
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
    dap.adapters.go = {
      aliases = ["delve"];
      packages = [pkgs.delve];
      # read when a session starts, never at startup
      config = lib.generators.mkLuaInline ''
        function(...) return dofile(${builtins.toJSON "${./_delve.lua}"})(...) end
      '';
    };
    # defaults of `dap.config("go", ...)` in a workspace file (plugins/core/workspace)
    workspace.dap.enrichers.go = ./_workspace_dap.lua;
    # `dap.config("go", ...)` (and "delve") completes `dap.GoConfiguration` (in the enricher)
    workspace.dap.types.go = {
      class = "dap.GoConfiguration";
      meta = ./_workspace_dap.lua;
    };
    neotest.adapters.neotest-golang.config = {
      go_test_args = ["-v" "-count=1" "-parallel=4" "-timeout=0"];
      # the dap strategy (<leader>dt) uses the `go` adapter above
      dap_mode = "manual";
      dap_manual_config = {
        type = "go";
        name = "neotest";
        request = "launch";
        mode = "test";
        outputMode = "remote";
      };
    };
    treesitter.grammars = ["go" "gomod" "gosum" "gowork" "gotmpl"];
  };
}
