# The `intellij-server` bundle (server + `lsp-router` + JBR), as a nix package. The plugin itself is
# not installed: its pin is only the source of the bundle's version and checksums
# (`lua/intellij-lsp/server_bundles.lua`, the table its own download uses), so
# `tack update intellij-lsp` moves the server.
# The bundle carries its own JBR; autoPatchelf points its ELF files at nix libraries (needed on
# NixOS), a library the JBR only uses for a GUI (X11, sound) is left unresolved.
{
  lib,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  stdenv,
  zlib,
  libgcc,
  freetype,
  src,
}: let
  bundles = builtins.readFile "${src}/lua/intellij-lsp/server_bundles.lua";
  q = "'([^']+)'";
  version = builtins.head (builtins.match ".*M\\.version = ${q}.*" bundles);
  # { aarch64, x86_64 } of the linux entry of `M.sha256`
  sha256 = let
    m = builtins.match ".*\n  linux = \\{\n +aarch64 = ${q},\n +x86_64 = ${q},.*" bundles;
  in {
    aarch64 = builtins.elemAt m 0;
    x86_64 = builtins.elemAt m 1;
  };
  arch =
    if stdenvNoCC.hostPlatform.isAarch64
    then "aarch64"
    else "x86_64";
  suffix = lib.optionalString (arch == "aarch64") "-aarch64";
in
  stdenvNoCC.mkDerivation {
    pname = "intellij-server";
    inherit version;
    src = fetchurl {
      url = "https://download.jetbrains.com/language-server/intellij-server/${version}/intellij-server-${version}${suffix}.tar.gz";
      sha256 = sha256.${arch};
    };

    nativeBuildInputs = [autoPatchelfHook];
    buildInputs = [stdenv.cc.cc.lib zlib libgcc freetype];
    autoPatchelfIgnoreMissingDeps = true;
    dontStrip = true;

    installPhase = ''
      runHook preInstall
      mkdir -p $out
      cp -r . $out
      runHook postInstall
    '';

    meta = {
      description = "JetBrains' IntelliJ language server bundle (java / kotlin)";
      homepage = "https://github.com/JetBrains/intellij-lsp.nvim";
      # unfree (EULA.txt in the bundle, accepted by `--eula <hash>`: ./_lsp.lua), not declared: it would
      # need `allowUnfree` in every nixpkgs this config is built with
      platforms = ["x86_64-linux" "aarch64-linux"];
      mainProgram = "intellij-server";
    };
  }
