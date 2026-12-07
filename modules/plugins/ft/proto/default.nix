# protobuf: buf (lsp: `buf lsp serve`, and formatter) and the treesitter grammar.
{
  flake.wrappers.neovim = {pkgs, ...}: {
    lsp.servers.buf_ls = {
      package = pkgs.buf;
      config = {
        filetypes = ["proto"];
        root_markers = ["buf.yaml" ".git"];
      };
    };
    format.formatters.buf = {
      package = pkgs.buf;
      filetypes = ["proto"];
    };
    treesitter.grammars = ["proto"];
  };
}
