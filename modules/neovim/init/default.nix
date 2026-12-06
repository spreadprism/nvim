# Generates the single init.lua the wrapper runs. Nothing is `require`d at startup:
# every source is inlined into one file at build time.
#
# A `modules/**/init.lua` is inlined once its module declares it, keyed by its directory
# relative to `modules/` (`neovim/lze`, `plugins/tokyonight`, ...), so names only
# need to be unique per path. Not declared means not added. Lower order runs first:
#   initLua.modules.${config.nvim-lib.moduleName ./.}.order = 200;   # default 1000
#   initLua.modules.${config.nvim-lib.moduleName ./.} = {};          # just add it
# (`moduleName ./.` from modules/plugins/foo/default.nix is "plugins/foo")
# Every `<repo>/lua/*.lua` runs at 1000 too, sorted by file name, before the modules.
# Runtime files (`lsp/`, `after/ftplugin/`, ...) can be generated with `configFiles`.
# Anything else can still go in directly, ordered like zsh's `zshrc.content`:
#   initLua.content = lib.mkOrder 200 (config.nvim-lib.inlineLua ./foo.lua);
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

    # "<dir relative to modules/>" -> its init.lua
    modulesDir = root + /modules;
    moduleName = dir: lib.removePrefix "${toString modulesDir}/" (toString dir);
    moduleLua = lib.pipe (lib.filesystem.listFilesRecursive modulesDir) [
      (builtins.filter (p: baseNameOf p == "init.lua"))
      (map (p: {
        name = moduleName (dirOf p);
        value = p;
      }))
      builtins.listToAttrs
    ];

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
        chmod -R u+w $out
        ${lib.concatStrings (lib.mapAttrsToList (dest: src: ''
            install -Dm444 ${lib.escapeShellArg "${src}"} "$out"/${lib.escapeShellArg dest}
          '')
          config.configFiles)}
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

    options.initLua.modules = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options.order = lib.mkOption {
          type = lib.types.int;
          default = 1000;
          description = "`lib.mkOrder` of this module's init.lua, lower runs first.";
        };
      });
      default = {};
      description = "`<module>/init.lua` files to inline: only declared modules are added.";
    };

    options.nvim-lib.moduleName = lib.mkOption {
      type = lib.types.raw;
      readOnly = true;
      default = moduleName;
      description = "Key of a module dir in `initLua.modules`: `moduleName ./.` is its path relative to `modules/`.";
    };

    options.configFiles = lib.mkOption {
      type = lib.types.attrsOf lib.types.path;
      default = {};
      example = lib.literalExpression ''{ "lsp/lua_ls.lua" = ./lua_ls.lua; }'';
      description = ''
        Files of the config dir (on the runtimepath, `after/` included), by path relative to it.
        For generated content: `pkgs.writeText "name" "..."`.
      '';
    };

    options.nvim-lib.inlineLua = lib.mkOption {
      type = lib.types.raw;
      readOnly = true;
      default = inlineLua;
      description = "Read a lua file as an `initLua.content` chunk, wrapped in `do ... end`.";
    };

    config.initLua.modules.${moduleName ./.}.order = 0;

    config.initLua.content = lib.mkMerge (
      map inlineLua luaFiles
      ++ lib.mapAttrsToList (
        name: m:
          if moduleLua ? ${name}
          then lib.mkOrder m.order (inlineLua moduleLua.${name})
          else throw "initLua.modules.${name}: no modules/${name}/init.lua"
      )
      config.initLua.modules
    );

    # interpolated: a derivation would otherwise reach lua as a table
    config.settings.config_directory = "${configDir}";
  };
}
