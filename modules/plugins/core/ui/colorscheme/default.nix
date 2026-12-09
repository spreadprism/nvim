# Which colorscheme module is active: one of the scheme dirs next to this file.
# Each scheme gates its spec on this name, so only the picked one is built:
#   flake.wrappers.neovim.colorscheme = "tokyonight";
#
# Compiled (`compile_colorscheme`, default true): at build time a headless neovim runs the
# scheme's init.lua (with the same `info`) and ./_compile.lua writes every highlight it defined
# to `colors/neonix.lua`, plain `nvim_set_hl` calls. At startup ./init.lua (order 250, before
# the icons at 300 and everything that defines highlights) only runs `:colorscheme neonix`:
# the scheme plugin is installed lazy (`:packadd` it for `:colorscheme tokyonight`) and never
# loaded. Off, the scheme's init.lua is inlined at order 250 and runs at startup.
#
# Colors and highlights any module can override, whatever the scheme (passed through nixInfo as
# `info.colorscheme`, each scheme's init.lua applies them through its own hooks):
#   on_colors.<name> = "#rrggbb";        palette entry, by the scheme's own names
#                                        (tokyonight: `blue`, `bg`, ...)
#   on_highlights.<Group> = { fg = "blue"; bold = true; };   `nvim_set_hl` spec, replaces the group
# In a highlight, a `fg` / `bg` / `sp` naming a palette entry (dotted for a nested one:
# tokyonight's "git.add") is replaced by its color, a color neovim knows is used as is
# ("#rrggbb", "NONE", "red"), anything else is dropped (another scheme's palette name). Two
# modules setting the same key conflict: use
# `lib.mkForce` to win.
#
# Plugin highlights: `info.colorscheme.plugins` is the repo name (`hop.nvim`, `nvim-dap-ui`, ...)
# of every enabled spec, from the tack lock. A scheme's init.lua maps it to its own plugin
# groups (tokyonight: `groups.plugins`, keyed by repo name): the schemes cannot detect lze
# plugins themselves (they only know lazy.nvim / vim.pack).
{root, ...}: {
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: let
    # what the scheme's init.lua reads through nixInfo: `info.colorscheme` and `info.<scheme>`
    info = pkgs.writeText "colorscheme-info.lua" "return ${
      lib.generators.toLua {} (lib.filterAttrs (n: _: n == "colorscheme" || n == config.colorscheme) config.info)
    }\n";
    compiled =
      pkgs.runCommandLocal "colors-neonix.lua" {
        nativeBuildInputs = [config.package];
      } ''
        export HOME=$TMPDIR XDG_CACHE_HOME=$TMPDIR/cache XDG_STATE_HOME=$TMPDIR/state XDG_DATA_HOME=$TMPDIR/data
        nvim --headless --clean -l ${./_compile.lua} "$out" neonix \
          ${./. + "/${config.colorscheme}/init.lua"} ${info} ${config.specs.${config.colorscheme}.data}
        test -s "$out"
      '';
    # repo name of every enabled spec that is a pin (`specs.hop` -> `hop.nvim`)
    lock = lib.importJSON (root + /.tack/pins.lock.json);
    plugins = lib.pipe config.settings.cats [
      (lib.filterAttrs (name: enabled: enabled && lock ? ${name}.repo))
      (lib.mapAttrsToList (name: _: lock.${name}.repo))
      lib.naturalSort
    ];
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
    options.compile_colorscheme = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Compile the colorscheme to `colors/neonix.lua` at build time.";
    };
    options.colorscheme = lib.mkOption {
      type = lib.types.enum schemes;
      default = "tokyonight";
      description = ''
        Name of the active colorscheme module (a dir under plugins/core/colorscheme).
        Only the selected scheme builds its plugin and init.lua.
      '';
    };
    config = lib.mkMerge [
      {
        info.colorscheme = {inherit (config) on_colors on_highlights; inherit plugins;};
      }
      (lib.mkIf (!config.compile_colorscheme) {
        initLua.modules."${config.nvim-lib.moduleName ./.}/${config.colorscheme}".order = 250;
      })
      (lib.mkIf config.compile_colorscheme {
        configFiles."colors/neonix.lua" = compiled;
        initLua.modules.${config.nvim-lib.moduleName ./.}.order = 250;
      })
    ];
  };
}
