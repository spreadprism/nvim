# venv-selector: picks the python environment (venv / conda / uv) of a project and restarts the
# python LSP servers on it, lazy: lze loads it on the first python buffer (it restores the cached
# venv of the project on BufEnter). `:VenvSelect`, <localleader>e (../init.lua). Configured from
# ./init.lua (order 1000). Its searches run `fd`.
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs.venv-selector = {
      data = config.nvim-lib.neovimPlugins.venv-selector;
      lazy = true;
      runtimePkgs = [pkgs.fd];
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
