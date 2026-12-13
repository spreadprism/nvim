# database: a database workbench that is part of this config (design: ./PLAN.md). The frontend
# is the dbab workbench (./lua, ./plugin: a local plugin, `require("database")`), the backend is
# ./engine, a Go program holding the real connections (PostgreSQL, MySQL / MariaDB, SQLite),
# built here and started by the frontend on first use. No vim-dadbod, no CLI clients.
# Lazy: lze loads it on `:Database` (<leader>bb). Configured from ./init.lua (order 1000).
#
# Workspace connections (./_workspace.lua), typed per database in a `.nvim.lua` (./_meta.lua),
# removed when the workspace file is unloaded:
#   db.connection("postgres", { name = "dev", username = "app", password = "secret", db = "app" })
#   db.connection("sqlite", { name = "local", path = "app.db" })
# Completion: blink's `database` source in the workbench's editors (plugins/core/editing/blink/cmp).
{
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: let
    engine = pkgs.buildGoModule {
      pname = "database-engine";
      version = "0";
      src = ./engine;
      # the engine's dependencies, fetched once: after a change of engine/go.mod, build, and
      # replace this with the `got:` hash of the error
      vendorHash = "sha256-vFw7o1h6eh8Ou1R0d9IOR+cktlsg/beWKDxTblAZu0Y=";
      env.CGO_ENABLED = 0;
      ldflags = ["-s" "-w"];
      meta.mainProgram = "database-engine";
    };
    # only the plugin tree: an edit of the engine does not rebuild the plugin
    plugin = config.nvim-lib.mkPlugin "database" (lib.fileset.toSource {
      root = ./.;
      fileset = lib.fileset.unions [./lua ./plugin];
    });
  in {
    specs.database = {
      data = plugin;
      lazy = true;
      # its types (`Database.HooksConfig`) in a workspace file too
      lazydev.files = [".nvim.lua"];
    };
    info.database.engine = lib.getExe engine;
    # the `db` global of a workspace file
    workspace.trackers.db = ./_workspace.lua;
    # its types for the agent writing a `.nvim.lua` (plugins/core/workspace's pi skill)
    agents.skills.neovim-workspace.files."types/db.lua" = ./_meta.lua;
    lazydev.libraries = [
      {
        path = "${pkgs.writeTextDir "lua/workspace/db.lua" (builtins.readFile ./_meta.lua)}";
        files = [".nvim.lua"];
      }
    ];
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
