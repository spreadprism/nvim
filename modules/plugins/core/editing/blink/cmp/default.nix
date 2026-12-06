# blink.cmp: completion (insert mode and cmdline), lazy: lze loads it on DeferredUIEnter.
# The LSP setup (plugins/diagnostics/lsp, also on DeferredUIEnter) requires it first, so its
# capabilities are registered before any server starts. Configured from ./init.lua.
{
  flake.wrappers.neovim = {pkgs, ...}: {
    specs."blink.cmp" = {
      data = pkgs.vimPlugins.blink-cmp;
      lazy = true;
    };
    # tokyonight's highlight groups for blink.cmp (plugins/core/ui/colorscheme/tokyonight)
    info.tokyonight.plugins.blink = true;
    initLua.modules."plugins/core/editing/blink/cmp" = {};
  };
}
