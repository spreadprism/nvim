# tokyonight colorscheme: loaded at startup (a colorscheme can't be lazy), configured from ./tokyonight.lua.
{
  flake.wrappers.neovim = {config, ...}: {
    specs.tokyonight = {
      data = config.nvim-lib.neovimPlugins.tokyonight;
      config = builtins.readFile ./tokyonight.lua;
    };
  };
}
