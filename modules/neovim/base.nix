# The neovim wrapper itself. Feature modules extend it by setting
# `flake.wrappers.neovim = { ... }` from their own file; the definitions merge.
# init.lua and the config directory are generated in ./init.nix.
# Base packages on PATH whatever the enabled specs: the general CLI tools several plugins use
# (they still list them on their own spec too).
{
  flake.wrappers.neovim = {
    wlib,
    pkgs,
    ...
  }: {
    imports = [wlib.wrapperModules.neovim];
    runtimePkgs = with pkgs; [fd ripgrep curl jq file];
  };
}
