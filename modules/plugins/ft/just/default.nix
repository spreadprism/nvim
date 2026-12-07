# just: just-lsp (lsp). The treesitter grammar is in plugins/core/treesitter's base list.
{
  flake.wrappers.neovim = {pkgs, ...}: {
    lsp.servers.just.package = pkgs.just-lsp;
  };
}
