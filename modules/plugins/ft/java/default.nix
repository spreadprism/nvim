# java: jdtls (lsp, nvim-lspconfig's config; the old config used nvim-jdtls) and the
# treesitter grammar.
{
  flake.wrappers.neovim = {pkgs, ...}: {
    lsp.servers.jdtls = {
      package = pkgs.jdt-language-server;
      config.root_markers = ["gradlew" "mvnw" ".git" ".nvim.lua"];
    };
    treesitter.grammars = ["java"];
  };
}
