# nvim-dap-ui: floating views for a debug session (eval under the cursor, repl, console), lazy:
# lze loads it on the first `require("dapui")` (the <leader>d keymaps). Needs dap (../dap) and
# nio (plugins/core/nio). Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.dapui = {
      data = config.nvim-lib.neovimPlugins.dapui;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
