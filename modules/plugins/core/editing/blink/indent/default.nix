# blink.indent: indent scope guide, lazy: lze loads it on DeferredUIEnter. Configured from ./init.lua.
{
  flake.wrappers.neovim = {config, ...}: {
    specs."blink.indent" = {
      data = config.nvim-lib.neovimPlugins."blink.indent";
      lazy = true;
    };
    # the scope guide is dimmed like a comment (plugins/core/ui/colorscheme)
    on_highlights.BlinkIndentScope.link = "Comment";
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
