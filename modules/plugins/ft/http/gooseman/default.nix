# gooseman: HTTP / gRPC / WebSocket requests from `.http` files, each handed to a CLI (curl,
# grpcurl, websocat; jq pretty-prints JSON), lazy: lze loads it on the first http buffer or
# `:Honk`. No setup: its plugin/ file creates `:Honk`, its ftplugin starts its in-process LSP
# (completion, hover, code actions) and `]r` / `[r`. Keymaps (the old kulala ones) for the http
# buffers and the response window from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs.gooseman = {
      data = config.nvim-lib.neovimPlugins.gooseman;
      lazy = true;
      runtimePkgs = with pkgs; [
        curl
        grpcurl
        websocat
        jq
        yq-go
      ];
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
