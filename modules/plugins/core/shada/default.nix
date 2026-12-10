# Per workspace shada file (<cwd>/.nvim/shada): command / search history, marks, registers, jumplist kept per global
# cwd instead of one shared file. No plugin: ./init.lua (order 1000) points 'shadafile' at the
# cwd's file before neovim reads it (after init.lua), and switches on a global `:cd`.
{
  flake.wrappers.neovim = {config, ...}: {
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
