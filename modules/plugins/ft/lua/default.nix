# lua: lua-language-server (lsp config from nvim-lspconfig, see plugins/diagnostics/lsp).
# The libraries come from lazydev (./lazydev) or a project's .luarc.json.
{
  flake.wrappers.neovim = {pkgs, ...}: {
    lsp.servers.lua_ls.package = pkgs.lua-language-server;
  };
}
