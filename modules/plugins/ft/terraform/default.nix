# terraform / opentofu / hcl: tofu-ls (lsp, no semantic tokens: the treesitter highlighting
# stays), tofu fmt + terragrunt hclfmt (conform), tflint (nvim-lint), the treesitter grammars.
# (`.tf` files are filetype `terraform`.)
{
  flake.wrappers.neovim = {
    lib,
    pkgs,
    ...
  }: {
    lsp.servers.tofu_ls = {
      package = pkgs.tofu-ls;
      config.on_init = lib.generators.mkLuaInline ''
        function(client)
          client.server_capabilities.semanticTokensProvider = nil
        end
      '';
    };
    format.formatters.tofu_fmt = {
      package = pkgs.opentofu;
      filetypes = ["terraform" "terraform-vars"];
    };
    format.formatters.terragrunt_hclfmt = {
      package = pkgs.terragrunt;
      filetypes = ["hcl"];
    };
    lint.linters.tflint = {
      package = pkgs.tflint;
      filetypes = ["terraform"];
    };
    treesitter.grammars = ["hcl" "terraform"];
  };
}
