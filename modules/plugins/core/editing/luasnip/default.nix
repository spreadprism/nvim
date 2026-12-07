# LuaSnip: snippet engine (blink.cmp's snippets preset), lazy: lze loads it on InsertEnter or on
# the first `require("luasnip")`. Snippets are lua files in ./snippets, one per filetype, passed
# to lua as `nixInfo.info.luasnip.snippets`. Choice-node keymaps and the choice ghost text in
# ./init.lua (order 1000). File templates: ./templates.
# Regex transformations need jsregexp, a C lib LuaSnip builds from a git submodule
# (`make install_jsregexp`) inside its own (read-only) store dir: built here from the
# `jsregexp` pin (.tack/pins.toml) into the place LuaSnip loads it from.
{inputs, ...}: {
  flake.wrappers.neovim = {config, ...}: {
    specs.luasnip = {
      data = config.nvim-lib.neovimPlugins.luasnip.overrideAttrs (old: {
        preInstall =
          (old.preInstall or "")
          + ''
            cp -r --no-preserve=mode ${inputs.jsregexp}/. deps/jsregexp
            make -C deps/jsregexp CC="$CC" INCLUDE_DIR=-I$PWD/deps/lua51_include LDLIBS=
            # what `make install_jsregexp` does
            cp deps/jsregexp/jsregexp.lua lua/luasnip-jsregexp.lua
            cp deps/jsregexp/jsregexp.so deps/luasnip-jsregexp.so
            rm -f deps/jsregexp/*.o deps/jsregexp/libregexp/*.o
          '';
      });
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
