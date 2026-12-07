# helm: helm_ls (lsp, with yaml-language-server for the yaml parts), the treesitter grammar.
# Neovim doesn't detect helm files: ./detect sets the filetypes helm_ls attaches to. ./init.lua
# runs on FileType helm (keymaps).
{
  flake.wrappers.neovim = {pkgs, ...}: {
    lsp.servers.helm_ls = {
      package = pkgs.helm-ls;
      config.settings."helm-ls".yamlls = {
        path = "${pkgs.yaml-language-server}/bin/yaml-language-server";
        diagnosticsLimit = 0;
      };
    };
    treesitter.grammars = ["helm"];
  };
}
