# blink.indent: indent scope guide, lazy: lze loads it on DeferredUIEnter. Configured from ./init.lua.
{
  flake.wrappers.neovim = {config, ...}: {
    specs."blink.indent" = {
      data = config.nvim-lib.neovimPlugins."blink.indent";
      lazy = true;
    };
    # the scope guide is dimmed like a comment (plugins/core/ui/colorscheme): the comment color,
    # not a link to `Comment`, which carries the schemes' italic (a slanted `¦`)
    on_highlights.BlinkIndentScope =
      {
        tokyonight.fg = "comment";
        catppuccin.fg = "overlay2";
      }
      .${config.colorscheme}
      or {link = "Comment";};
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
