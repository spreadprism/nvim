# neogit: magit-like git interface (status buffer, popups, commit / rebase editors), lazy: lze
# loads it on `:Neogit` or the first `require("neogit")` (the <leader>g keymaps). Uses the snacks
# picker, and diffview as its diff viewer when the diffview spec is enabled. Configured from
# ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.neogit = {
      data = config.nvim-lib.neovimPlugins.neogit;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
