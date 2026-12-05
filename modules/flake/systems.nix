# flake-parts wiring: supported systems and the nix-wrapper-modules flake module,
# which provides `flake.wrappers.<name>` (merged from every module that sets it),
# `flake.wrapperModules.<name>` and `perSystem.packages.<name>`.
{
  inputs,
  lib,
  ...
}: {
  imports = [inputs.wrappers.flakeModules.wrappers];
  systems = lib.platforms.all;
}
