# packages.luarc: the .luarc.json lua-language-server reads for this repo, so editing the
# config gets completions for the neovim runtime and every pinned plugin (store paths).
# `just luarc` links it to <repo>/.luarc.json (gitignored); rerun after changing pins.
{
  perSystem = {
    config,
    lib,
    pkgs,
    ...
  }: let
    nvim = config.packages.neovim.configuration;
  in {
    packages.luarc = pkgs.writeText "luarc.json" (builtins.toJSON {
      "$schema" = "https://raw.githubusercontent.com/sumneko/vscode-lua/master/setting/schema.json";
      runtime.version = "LuaJIT";
      diagnostics.globals = [
        "vim"
        "describe"
        "it"
        "before_each"
        "after_each"
        "assert"
        "pending"
        "spy"
        "stub"
        "mock"
      ];
      workspace = {
        checkThirdParty = false;
        library =
          [
            "${nvim.package}/share/nvim/runtime/lua"
            "\${3rd}/busted/library"
            "\${3rd}/luassert/library"
            "\${3rd}/luv/library"
          ]
          # every pin of the tack `plugins` group, enabled or not
          ++ lib.mapAttrsToList (_: p: "${p}/lua") nvim.nvim-lib.neovimPlugins;
      };
    });
  };
}
