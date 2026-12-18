# java / kotlin: the treesitter grammars. The language server is JetBrains' IntelliJ one
# (./intellij-lsp, `lsp.servers.intellij`): no `lsp.servers.jdtls`.
{
  flake.wrappers.neovim = {
    treesitter.grammars = ["java" "kotlin"];
  };
}
