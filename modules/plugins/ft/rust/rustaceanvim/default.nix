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
    # `dap.config("rust", ...)` in a workspace file (plugins/core/workspace): rustaceanvim only
    # registers its adapter for its own `:RustLsp debuggables`, so the same codelldb is declared
    # as the `rust` adapter, with the defaults of those configurations (./_workspace_dap.lua)
    dap.adapters.rust.config = {
      type = "server";
      host = "127.0.0.1";
      port = "\${port}";
      executable = {
        command = "codelldb";
        args = ["--port" "\${port}"];
      };
    };
    workspace.dap.enrichers.rust = ./_workspace_dap.lua;
    # `dap.config("rust", ...)` completes `dap.RustConfiguration` (declared in the enricher)
    workspace.dap.types.rust = {
      class = "dap.RustConfiguration";
      meta = ./_workspace_dap.lua;
    };
    # its adapter is part of the plugin: nothing more to install
    neotest.adapters."rustaceanvim.neotest".plugin = null;
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
