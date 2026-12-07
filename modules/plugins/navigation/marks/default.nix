# marks.nvim: marks shown in the sign column, plus its mark mappings (m, dm, m], ...), lazy:
# lze loads it on DeferredUIEnter. Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.marks = {
      data = config.nvim-lib.neovimPlugins.marks;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
