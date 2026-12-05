# lze + lzextras: the lazy loader every feature module registers its specs with.
{
  flake.wrappers.neovim = {config, ...}: {
    specs.lze = with config.nvim-lib.neovimPlugins; [
      lze
      {
        name = "lzextras";
        data = lzextras;
      }
    ];
  };
}
