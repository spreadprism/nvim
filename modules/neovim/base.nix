# The neovim wrapper itself. Feature modules extend it by setting
# `flake.wrappers.neovim = { ... }` from their own file; the definitions merge.
# init.lua and the config directory are generated in ./init.nix.
{
  flake.wrappers.neovim = {wlib, ...}: {
    imports = [wlib.wrapperModules.neovim];
  };
}
