# lze + lzextras: the lazy loader every feature module registers its specs with.
# ./init.lua exposes it as the `lze` global. A lazy plugin module looks like:
#   default.nix: specs.foo = { data = config.nvim-lib.neovimPlugins.foo; lazy = true; };
#   init.lua:    lze.load({ "foo", cmd = "Foo", after = function() ... end })
# (`for_cat` and `on_require` default to the spec name, see ./init.lua)
# During init.lua `lze.load` only queues: ./flush.lua (order 50000, after every module, before
# the profiler's finish at 100000) registers all the specs in one call.
# ./_meta.lua types the global for LuaLS (lazydev library on the word `lze`).
{
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: {
    lazydev.libraries = [
      {
        path = "${pkgs.writeTextDir "lua/meta/lze.lua" (builtins.readFile ./_meta.lua)}";
        words = ["lze"];
      }
    ];

    specs.lze = with config.nvim-lib.neovimPlugins; [
      {
        data = lze;
        # the `lze` global (./init.lua) is lze + lzextras
        lazydev.words = ["lze"];
      }
      {
        name = "lzextras";
        data = lzextras;
        lazydev.words = ["lze"];
      }
    ];

    # after nixInfo (the handlers read it), before any module calls lze.load
    initLua.modules.${config.nvim-lib.moduleName ./.}.order = 200;
    initLua.content = lib.mkOrder 50000 (config.nvim-lib.inlineLua ./flush.lua);
  };
}
