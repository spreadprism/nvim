# blink.indent: indent scope guide, lazy: lze loads it on DeferredUIEnter. Configured from ./init.lua.
{
  flake.wrappers.neovim = {pkgs, ...}: {
    specs."blink.indent" = {
      data = pkgs.vimPlugins.blink-indent;
      lazy = true;
    };
    # the scope guide is dimmed like a comment (plugins/core/ui/colorscheme)
    on_highlights.BlinkIndentScope.link = "Comment";
    initLua.modules."plugins/core/editing/blink/indent" = {};
  };
}
