# lze + lzextras: the lazy loader every feature module registers its specs with.
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: {
    specs.lze = with config.nvim-lib.neovimPlugins; [
      lze
      {
        name = "lzextras";
        data = lzextras;
      }
    ];

    # handlers must be registered before any spec is loaded (after nixInfo, which needs lze)
    initLua.content = lib.mkOrder 200 (config.nvim-lib.inlineLua ./lze.lua);
  };
}
