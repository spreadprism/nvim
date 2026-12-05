# Generates the single init.lua the wrapper runs. Nothing is `require`d at startup:
# every source is inlined into one file at build time.
#
# Contribute from any module, ordered like zsh's `zshrc.content`:
#   initLua.content = lib.mkOrder 200 (config.nvim-lib.inlineLua ./foo.lua);
# Lower order runs first. Every `<repo>/lua/*.lua` is appended at the default
# order (1000), sorted by file name.
{root, ...}: {
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) fileset;

    # wraps a source in `do ... end` so its locals stay file scoped, like a module would
    inlineLua = path: ''
      -- [[ ${lib.removePrefix "${toString root}/" (toString path)} ]]
      do
      ${lib.removeSuffix "\n" (builtins.readFile path)}
      end
    '';

    luaDir = root + /lua;
    luaFiles = lib.optionals (builtins.pathExists luaDir) (
      lib.pipe (builtins.readDir luaDir) [
        (lib.filterAttrs (n: t: t == "regular" && lib.hasSuffix ".lua" n))
        builtins.attrNames
        (builtins.sort builtins.lessThan)
        (map (n: luaDir + "/${n}"))
      ]
    );

    # same bytecode step the wrapper applies to its own generated lua
    compile = config.settings.compile_generated_lua or false;
    strip = lib.optionalString (compile != "debug") ", true";

    # the generated init.lua, plus the runtime dirs neovim still sources itself
    configDir =
      pkgs.runCommand "nvim-config" {
        passAsFile = ["init"];
        init = config.initLua.content;
      } ''
        mkdir -p $out
        cp -r ${runtimeDirs}/. $out/ 2>/dev/null || true
        ${
          if compile == false
          then ''cp "$initPath" $out/init.lua''
          else ''
            ${config.package.lua}/bin/lua -e '
              local src = io.read("*a")
              local f, err = load(src, "=init.lua")
              if not f then error(err) end
              io.write(string.dump(f${strip}))
            ' < "$initPath" > $out/init.lua
          ''
        }
      '';

    runtimeDirs = fileset.toSource {
      inherit root;
      fileset = fileset.unions (
        map (d: fileset.maybeMissing (root + "/${d}")) [
          "plugin"
          "ftplugin"
          "after"
        ]
      );
    };
  in {
    options.initLua.content = lib.mkOption {
      type = lib.types.lines;
      default = "";
      description = "Body of the generated init.lua. Merge with `lib.mkOrder <n>`, lower runs first.";
    };

    options.nvim-lib.inlineLua = lib.mkOption {
      type = lib.types.raw;
      readOnly = true;
      default = inlineLua;
      description = "Read a lua file as an `initLua.content` chunk, wrapped in `do ... end`.";
    };

    config.initLua.content = lib.mkMerge (
      [(lib.mkOrder 0 (inlineLua ./init.lua))]
      ++ map inlineLua luaFiles
    );

    # interpolated: a derivation would otherwise reach lua as a table
    config.settings.config_directory = "${configDir}";
  };
}
