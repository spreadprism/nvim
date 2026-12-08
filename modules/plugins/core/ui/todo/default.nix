# todo-comments: highlights TODO / FIX / NOTE / ... keywords in comments (also `TODO(name):`),
# lazy: lze loads it on DeferredUIEnter. Its search commands (`:TodoQuickFix`, `:TodoLocList`)
# run ripgrep through plenary (plugins/core/plenary). Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs.todo-comments = {
      data = config.nvim-lib.neovimPlugins.todo-comments;
      lazy = true;
      runtimePkgs = [pkgs.ripgrep];
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
