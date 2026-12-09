# overseer: task runner (cargo / make / just / vscode tasks, shell commands), lazy: lze loads it
# on its commands or the first `require("overseer")` (the <M-t>, <leader>t keymaps). Configured
# from ./init.lua (order 1000). Hooks into dap when dap loads (preLaunchTask / postDebugTask) and
# is neotest's consumer (plugins/testing/neotest).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.overseer = {
      data = config.nvim-lib.neovimPlugins.overseer;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
