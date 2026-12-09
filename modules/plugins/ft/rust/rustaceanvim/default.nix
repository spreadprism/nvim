# rustaceanvim: rust-analyzer client with rust extras (`:RustLsp ...`, its neotest adapter). A
# start plugin, not lze's: it is a filetype plugin (its `ftplugin/rust.lua` starts the server
# on the first rust buffer), nothing of it runs at startup. Options are `vim.g.rustaceanvim`,
# set by ./init.lua (order 1000). It manages rust-analyzer itself: no `lsp.servers.rust_analyzer`.
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs.rustaceanvim = {
      data = config.nvim-lib.neovimPlugins.rustaceanvim;
      # a project toolchain's rust-analyzer wins (the wrapper's PATH additions are suffixed)
      # codelldb: the debug adapter of `vim.g.rustaceanvim.dap` (./init.lua)
      runtimePkgs = [pkgs.rust-analyzer pkgs.vscode-extensions.vadimcn.vscode-lldb.adapter];
      lazydev.words = ["rustaceanvim"];
    };
    # its adapter is part of the plugin: nothing more to install
    neotest.adapters."rustaceanvim.neotest".plugin = null;
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
