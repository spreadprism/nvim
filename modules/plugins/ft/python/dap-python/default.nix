# dap-python: the `python` / `debugpy` debug adapter of nvim-dap (registered by the plugin, not
# through `dap.adapters`), lazy: lze loads it when dap loads (`User DapSetup`,
# plugins/debugging/dap). debugpy runs through `uv run --with debugpy`: no debugpy to install.
# The interpreter is venv-selector's (../venv-selector). Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs.dap-python = {
      data = config.nvim-lib.neovimPlugins.dap-python;
      lazy = true;
      # a project's uv wins (the wrapper's PATH additions are suffixed)
      runtimePkgs = [pkgs.uv];
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
