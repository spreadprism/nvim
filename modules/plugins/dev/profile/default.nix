# profile.nvim: lua profiler (chrome trace / perfetto), only built with `profiler = true`
# (e.g. in nvim_dev.nix). Off by default: when off nothing is defined.
#   ./startup.lua  order 1, right after vim.loader: `NVIM_PROFILE=start` records the
#                  whole startup (every module required later is instrumented)
#   ./init.lua     order 1000: `<leader>=p` starts / stops a recording and exports it
#   ./finish.lua   order 100000, the last chunk: "init.lua end" marker in the trace
# Trace markers (instant events on the thread track): "init.lua end", "UIEnter", "DeferredUIEnter".
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: {
    options.profiler = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Add profile.nvim, its startup hook and the `<leader>=p` toggle.";
    };
    config = lib.mkIf config.profiler {
      specs.profile.data = config.nvim-lib.neovimPlugins.profile;
      initLua.content = lib.mkMerge [
        (lib.mkOrder 1 (config.nvim-lib.inlineLua ./startup.lua))
        (lib.mkOrder 100000 (config.nvim-lib.inlineLua ./finish.lua))
      ];
      initLua.modules.${config.nvim-lib.moduleName ./.} = {};
    };
  };
}
