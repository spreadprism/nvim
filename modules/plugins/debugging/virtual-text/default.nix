# nvim-dap-virtual-text: variable values shown inline while debugging, lazy: loaded when dap is
# (`User DapSetup`, ../dap). Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.nvim-dap-virtual-text = {
      data = config.nvim-lib.neovimPlugins.nvim-dap-virtual-text;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
