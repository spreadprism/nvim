# markdown: marksman (lsp), also in the markdown-like prompt / chat buffers. The treesitter
# grammars are in plugins/core/treesitter's base list.
{
  flake.wrappers.neovim = {pkgs, ...}: {
    lsp.servers.marksman = {
      package = pkgs.marksman;
      config.filetypes = [
        "markdown"
        "markdown.mdx"
        "pi-chat-history"
        "pi-chat-prompt"
        "crust_input"
        "crust_output"
      ];
    };
  };
}
