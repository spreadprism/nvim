# luau: luau-lsp (lsp) and the treesitter grammar.
{
  flake.wrappers.neovim = {pkgs, ...}: {
    lsp.servers.luau_lsp.package = pkgs.luau-lsp;
    treesitter.grammars = ["luau"];
  };
}
