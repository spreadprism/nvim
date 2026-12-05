# General keymaps (./init.lua), registered through the `wk` global that ./which-key sets up
# at 210. Runs right after it (220) so every later module can rely on the base mappings.
{
  flake.wrappers.neovim = {config, ...}: {
    initLua.modules.${config.nvim-lib.moduleName ./.}.order = 220;
  };
}
