# LuaSnip: snippet engine (blink.cmp's snippets preset), lazy: lze loads it on
# DeferredUIEnter or on the first `require("luasnip")`. From nixpkgs, not a pin: its build
# ships jsregexp (a C lib) for regex transformations. Snippets are lua files in ./snippets,
# one per filetype, passed to lua as `nixInfo.info.luasnip.snippets`. Choice-node keymaps and
# the choice ghost text in ./init.lua (order 1000). File templates: ./templates.
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs.luasnip = {
      data = pkgs.vimPlugins.luasnip;
      lazy = true;
    };
    info.luasnip.snippets = "${./snippets}";
    # ghost text listing the choices of the active choice node
    on_highlights.LuasnipChoice = {
      fg = "purple";
      bg = "NONE";
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
