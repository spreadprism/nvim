# Shared symbols (git states, diagnostic severities, separators): plain nix data in
# ./_symbols.nix, read in lua as `nixInfo.info.symbols` (no init.lua). Every leaf is a
# `mkDefault`, so any module can override one: `info.symbols.error = "E";`
{
  flake.wrappers.neovim = {lib, ...}: {
    info.symbols = lib.mapAttrsRecursive (_: lib.mkDefault) (import ./_symbols.nix);
  };
}
