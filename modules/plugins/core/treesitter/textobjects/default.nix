# nvim-treesitter-textobjects (main branch: queries + lua, no `plugin/` file): its
# `textobjects` queries feed mini.ai's treesitter objects (plugins/core/editing/mini/ai, which
# loads it as a dependency) and the swap / move keymaps of ./init.lua (order 1000). Lazy: lze
# loads it on the first `require` (a keymap) or with mini.ai.
{
  flake.wrappers.neovim = {config, ...}: {
    specs.nvim-treesitter-textobjects = {
      data = config.nvim-lib.neovimPlugins.nvim-treesitter-textobjects;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
