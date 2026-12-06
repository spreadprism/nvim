# Which colorscheme module is active: one of the scheme dirs next to this file.
# Each scheme gates its spec on this name, so only the picked one is built; its init.lua is
# registered here at order 250 (before the icons at 300 and everything that defines highlights:
# a colorscheme starts with `hi clear`):
#   flake.wrappers.neovim.colorscheme = "tokyonight";
#
# Colors and highlights any module can override, whatever the scheme (passed through nixInfo as
# `info.colorscheme`, each scheme's init.lua applies them through its own hooks):
#   on_colors.<name> = "#rrggbb";        palette entry, by the scheme's own names
#                                        (tokyonight: `blue`, `bg`, ...; catppuccin: `mauve`, ...)
#   on_highlights.<Group> = { fg = "blue"; bold = true; };   `nvim_set_hl` spec, replaces the group
# In a highlight, a `fg` / `bg` / `sp` naming a palette entry is replaced by its color, anything
# else is used as is ("#rrggbb", "NONE", ...). Two modules setting the same key conflict: use
# `lib.mkForce` to win.
{
  flake.wrappers.neovim = {
    config,
    lib,
    ...
  }: let
    # every subdir here is a scheme module, named after its dir
    schemes = lib.pipe (builtins.readDir ./.) [
      (lib.filterAttrs (_: t: t == "directory"))
      builtins.attrNames
    ];
  in {
    options.on_colors = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = {};
      example = {bg = "#1a1b26";};
      description = "Palette overrides of the active colorscheme, by its own color names.";
    };
    options.on_highlights = lib.mkOption {
      type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
      default = {};
      example = {FylerGitStaged = {fg = "green";};};
      description = ''
        Highlight groups set by the active colorscheme (`nvim_set_hl` specs). `fg` / `bg` / `sp`
        naming a palette entry resolve to that color.
      '';
    };
    options.colorscheme = lib.mkOption {
      type = lib.types.enum schemes;
      default = "tokyonight";
      description = ''
        Name of the active colorscheme module (a dir under plugins/core/colorscheme).
        Only the selected scheme builds its plugin and init.lua.
      '';
    };
    config = {
      info.colorscheme = {inherit (config) on_colors on_highlights;};
      initLua.modules."${config.nvim-lib.moduleName ./.}/${config.colorscheme}".order = 250;
    };
  };
}
