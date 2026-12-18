# neonix: dendritic neovim config on nix-wrapper-modules

A neovim distribution built with [nix-wrapper-modules](https://github.com/nix-community/nix-wrapper-modules)
and flake-parts. Every `.nix` file under `modules/` is a flake-parts module, auto-imported by
import-tree. Features extend one shared wrapper by setting `flake.wrappers.neovim = { ... }`;
the definitions merge.

## Layout

```
flake.nix                 mkFlake + import-tree ./modules; passes `root` (repo path) to every module
.tack/                    input pins (tack replaces flake.lock): pins.toml, pins.lock.json, default.nix
modules/
  flake/                  flake-level wiring, not the editor
    systems.nix           supported systems, imports the wrappers flake module
    outputs.nix           overlays, nixosModules / homeModules, packages.default
    devshell.nix          devShell (tack, just, bat, nvim_dev), packages.neovim-dev, pre-commit hook
  neovim/                 the editor core
    base.nix              imports wlib.wrapperModules.neovim
    lib.nix               `config.nvim-lib.*` helpers, `runtimePkgs` per spec, `settings.cats`
    init/                 generates the single init.lua (see "init.lua generation")
    opts/                 options + leader keys          (init.lua order 10)
    nixInfo/              `nixInfo` global for nix values (order 100)
    lze/                  lze + lzextras lazy loader     (order 200)
    version/              commit hash as `nixInfo(nil, "info", "rev" | "shortRev")` (no init.lua)
    agents/               `agents.skills.<name>` option: pi skills explaining parts of this config
                          (SKILL.md + files), built into `agents.out.<name>` for pi's `skills`
  plugins/
    core/keymaps/         general keymaps via `wk.add` (order 220)
      which-key/          keymap hints popup, lazy (DeferredUIEnter); `wk` global at order 210
                          queues `wk.add` calls until then
    core/icons/           `icons` option + one dir per provider (order 300); custom icons are
                          nix data (./_*.nix) read in lua as `nixInfo.info.icons.<table>`
      devicon/            default, nvim-web-devicons, lazy (lze `on_require`)
    core/colorscheme/     `colorscheme` option + one dir per scheme; compiled at build time
                          (`compile_colorscheme`): a headless nvim runs the scheme's init.lua and
                          ./_compile.lua dumps the highlights to `colors/neonix.lua` (order 250)
      tokyonight/         default (the only one)
    core/editing/blink/   blink.cmp (./cmp), blink.pairs, blink.indent, blink.lib (their shared lua
                          lib): one dir each; the rust libs of cmp / pairs are built by nix from
                          the pin into the plugin's `lib/`
    core/editing/mini/    mini.ai, mini.move, mini.surround: one dir each, lazy; mini.ai loads
                          nvim-treesitter-textobjects (core/treesitter/textobjects) first
    core/editing/grug-far/  search / replace (ripgrep), lazy (`:GrugFar`, require from <M-r> / <M-R>)
    core/editing/quicker/ quickfix list, lazy (DeferredUIEnter), <M-q> toggle
    core/editing/smart-paste/  re-indent on p / P / gp / gP, lazy (DeferredUIEnter)
    core/editing/puppeteer/  string -> f-string / template string, lazy (lze `ft`)
    core/editing/treesj/  split / join (`gs` / `gj`), lazy (`:TSJSplit` / `:TSJJoin`)
    core/editing/undotree/  undotree (jiaoshijie), lazy (require from <M-u>)
    core/editing/neogen/  annotations / docstrings as luasnip snippets, lazy (require from `gca`)
    core/editing/osc52/   neovim's built-in OSC 52 clipboard over SSH (`vim.g.clipboard`), no plugin
    core/editing/luasnip/ LuaSnip (+ its jsregexp C lib, built from the `jsregexp` pin), lazy
                          (InsertEnter); snippets in
                          ./snippets (one lua file per filetype), file templates in ./templates
                          (expanded into empty buffers on BufEnter, from ./templates/files)
    core/editing/conform/ `format.formatters.<name>` option (conform name: package, filetypes,
                          priority, config), format on save: the filetype's formatters, else the
                          LSP's (if a client can), then "*" (trim_whitespace); lazy (BufWritePre);
                          `fmt.<ft> = false | { ... }` workspace tracker + types
    core/treesitter/      `treesitter.allGrammars` (default: all ~320) or `treesitter.grammars`:
                          parsers + queries (not plugins: from nixpkgs' nvim-treesitter, built
                          together) joined into one start plugin (`treesitter-grammars`);
                          highlighting on FileType; the nvim-treesitter pin lazy (its plugin/ files)
      context/ endwise/ textobjects/   treesitter-context, endwise, textobjects (swap / move
                          keymaps, queries for mini.ai)
    core/ui/fold/         fold options + nvim-origami (LSP / treesitter folds, fold text), lazy
                          (DeferredUIEnter)
    core/ui/todo/         todo-comments (TODO / FIX / ... keywords in comments), lazy (DeferredUIEnter)
    core/ui/visual-whitespace/  whitespace glyphs inside the visual selection, lazy (DeferredUIEnter)
    core/ui/scrollbar/    nvim-scrollbar (v2 config: `scrollbar` / `providers` / `exclude`), lazy
                          (DeferredUIEnter)
    core/ui/noice/        noice (cmdline, messages, notifications, LSP progress; + nui), lazy
                          (DeferredUIEnter); routes for the skipped messages and `:!` output
    core/ui/splits/       window resize submode (`<C-w>r`, then h/j/k/l): smart-splits + submode,
                          lazy (DeferredUIEnter)
    core/snacks/          snacks.nvim: picker (<leader><leader>, <M-g>, <M-f>, <M-m>, <leader>f*), input,
                          image; lazy (DeferredUIEnter / require), `Snacks` global
    core/nio/             nio, async library of neotest and dapui; lazy (on require)
    core/overseer/        overseer task runner (<M-t>, <leader>!, <leader>t*), lazy (cmd / require);
                          dap integration on `User DapSetup`, neotest consumer
    core/plenary/         plenary, lua library other plugins `require`; lazy (on require)
    core/workspace/       project configuration from the cwd's `.nvim.lua` (see "Workspace"): our own
                          loader, no plugin; <leader>ww, <localleader>r / t / u (reload / trust / untrust) in a `.nvim.lua` buffer; its SKILL.md (pi skill `neovim-workspace`): writing a `.nvim.lua`, adding a tracker
    core/shada/           one shada file per global cwd (<cwd>/.nvim/shada, dir made on write), set before startup reads it,
                          switched on a global `:cd`; no plugin
    core/direnv/          the cwd's `.envrc` env applied to `vim.env` (async `direnv export json`, first
                          load on UIEnter), reloaded on a global `:cd` and when a file it depends on changes; an allowed
                          `.envrc` stays allowed when saved from nvim; :Direnv{Reload,Allow,Deny,Info}, <leader>we,
                          <localleader>r / t / u in an `.envrc` buffer; no plugin
    core/symbols/         shared glyphs (git states, diagnostics, separators) as nix data,
                          `nixInfo.info.symbols` in lua; override a leaf with `info.symbols.<k>`
    core/filesystem/      fyler, the file explorer (order 1000; its other lua files at 999): lazy
                          (lze: `:Fyler`, require, directory buffer), eager on `nvim <dir>`;
                          `-` dir of the current buffer, `_` cwd
    diagnostics/lsp/      `lsp.servers.<name>` option: builds the config dir's `lsp/<name>.lua` (from
                          nvim-lspconfig) + `after/lsp/<name>.lua` (nix overrides); init.lua only
                          calls `vim.lsp.enable`; nvim-lspconfig only installed if a config requires it
    diagnostics/trouble/  trouble (diagnostics list: <M-d> buffer, <M-D> all), lazy (`:Trouble`)
    diagnostics/lint/     `lint.linters.<name>` option (nvim-lint name: package, filetypes, priority,
                          config), lint on write from the project root; lazy (BufWritePost);
                          no linter declared = no plugin; `lint.<ft> = false | { ... }`
                          workspace tracker + types
    debugging/            dap (`dap.adapters.<name>` option: config, aliases, packages; fires
                          `User DapSetup` when loaded), dapui, virtual-text: one dir each, lazy
    database/             database workbench (PLAN.md): the dbab frontend copied in (./lua, module
                          `database`) on a Go engine (./engine, built by nix); lazy (`:Database*`,
                          <leader>bb); `db.connection` workspace tracker + types; blink source in
                          sql buffers. Grid lines carry a concealed row id (`/<n> `, ui/rowid):
                          editing diffs by id (edit = UPDATE, line gone = DELETE, line without
                          id = INSERT); `<CR>` / `<Tab>` open a cell in a float, `K` a
                          formatted one like an LSP hover (`view_floating`: shown, entered on a
                          second `K`); `:w` / closing a float, or `:w` in its `<C-w>T` tab
                          (`acwrite`), sets the grid cell, the DB on `:w` in the result; `clear_modifications` redraws the page from the rows as read (drops
                          the unsaved edits); a value over
                          `result.max_width` is replaced by its column's `result.placeholders`
                          or cut with `…` (`parser.mask`), and is edited in the float only; `gy` / `gY` (+ `copy_json`) yank as JSON, `y` is Vim's yank
                          minus the ids; `*_cell` keys move a cell at a time (`ui/gridnav`)
    codecompanion/        codecompanion (AI chat / inline / ACP agents, copilot adapter by default),
                          lazy (`:CodeCompanion*`, require from <leader>a*); blink source self-registers
    git/neogit/           neogit (status buffer <leader>gg, popups <leader>g<localleader><key>), lazy
                          (`:Neogit`, require); diffview as diff viewer only if its spec is enabled
    git/gitsigns/         hunk signs, line blame (<M-b>, buffer-local), lazy (DeferredUIEnter /
                          `:Gitsigns`); feeds heirline's counts and the scrollbar's git marks
    git/worktrunk/        git worktrees through `wt` (nixpkgs), no plugin: `worktrunk` global whose
                          parts (_cli, _actions, _buffers, _picker) are loaded from the store on first
                          use; snacks picker, a switch `:cd`s + moves the buffers + `User
                          WorktrunkSwitch`; <leader>gw / gW / gc / gC / gm / gM / gx
    git/atlas/            atlas: jira / github issues, PRs, reviews, pipelines; lazy (`:Atlas`);
                          <leader>g{i,p,r,P,I,b}; `atlas.jira` / `atlas.github` options (views,
                          bookmarks; Jira token from a file, e.g. sops), on with either provider's
                          settings + a view; curl + gh on PATH
    git/diffview/         diffview-plus fork (pin `diffview`): diffs, file history, merge tool; lazy
                          (`:Diffview*`, require from <leader>gs / gd / gh and neogit); own keymaps
                          (defaults disabled), file panel highlights via `on_highlights`
    testing/neotest/      `neotest.adapters.<name>` option (lua module = pin name: config, packages),
                          <leader>u keymaps; lazy (`:Neotest`, require)
    ft/                   per filetype: `ft/<ft>/init.lua` is the body of a `FileType <ft>`
                          autocmd (`local args = ...`, order 1000); plugins for it in `ft/<ft>/<plugin>/`
      java/intellij-lsp/  the java / kotlin LSP (no jdtls): JetBrains' `intellij-server` as
                          `lsp.servers.intellij`, config `lsp/intellij.lua` = ./_lsp.lua (launch via
                          lsp-router + EULA hash, build root, init options, inlay hint settings,
                          document version fix); no plugin. The bundle built by nix (./_server.nix,
                          version + hashes from the intellij-lsp pin's server_bundles.lua, the pin
                          is not installed); `intellij_lsp.region`, `intellij_lsp.license.token_file`
                          (sops path, read at load) -> the server's `INTELLIJ_SERVER_LICENSE`
      rust/rustaceanvim/  rustaceanvim (start plugin: a filetype plugin; `vim.g.rustaceanvim`), owns
                          rust-analyzer + the rust neotest adapter
      lua/lazydev/        lazydev (lua buffers): every plugin spec is a LuaLS library, triggered by
                          its pin name + `specs.<name>.lazydev.{mods,words,files}`
      python/venv-selector/  venv-selector (python buffers, lazy `ft`): venv picker, restarts the LSPs
      python/dap-python/  dap-python: the `python` dap adapter (debugpy via uv), lazy (`User DapSetup`)
      http/gooseman/      gooseman (kulala replacement): `.http` requests through curl / grpcurl /
                          websocat, lazy (lze `ft` / `:Honk`); old kulala keymaps on <localleader>
    navigation/           one dir per plugin: hop (<M-w> / <M-;>, f F t T), tabout, marks,
                          tmux (vim-tmux-navigator, only in tmux). Not here: herdr (the `herdr`
                          global, <C-arrows> into herdr panes) and context-socket (the read-only
                          socket pi reads) are wrapper modules of the workbench repo
                          (spreadprism/workbench, modules/nvim), added by the full config
                          (nixdots, features/workbench); they use the `wk` global, `initLua`,
                          `configFiles` and `lazydev.libraries` of this config
    dev/profile/          profile.nvim, only with `profiler = true` (nvim_dev.nix); startup hook
                          at order 1, `<leader>=p` toggle at 1000
lua/*.lua                 (optional) inlined at order 1000, sorted by name
plugin/ ftplugin/ after/  (optional) copied into the config dir, sourced by neovim itself
nvim_dev.nix              local wrapper module applied only by `nvim_dev` (packages.neovim-dev)
.pi/skills/               project skills for pi (see "Skills")
  add-plugin/SKILL.md     step-by-step: pin, feature dir, init.lua, verify
test/                     sandbox cwd for nvim_dev (test/.nvim.lua is picked up there)
scripts/                  on PATH via .envrc
  bench/startup           build + time headless startup
  readme-startup          write the bench summary into README.md (pre-commit hook)
justfile                  `just render`, `just bench::startup`, `just bench::readme`
```

## Feature module pattern

A feature is a directory with a `default.nix` and usually an `init.lua`:

```nix
# modules/plugins/foo/default.nix
{
  flake.wrappers.neovim = {config, lib, ...}: {
    specs.foo.data = config.nvim-lib.neovimPlugins.foo;          # start plugin
    # specs.foo = { data = ...; lazy = true; };                  # lazy, loaded via lze
    initLua.modules.${config.nvim-lib.moduleName ./.}.order = 1000; # inline ./init.lua
  };
}
```

- Optional features use `config = lib.mkIf cond { ... }`. When off, define nothing:
  no `enable = false`, just don't add the spec or the `initLua.modules` entry.
- `config.nvim-lib.neovimPlugins.<name>`: every pin in tack's `plugins` group, built as a plugin.
- `specs.<name>.runtimePkgs`: packages put on PATH only while that spec is enabled.
- `settings.cats.<spec>`: enabled state of each top-level spec, read in lua through
  `nixInfo(false, "settings", "cats", "<spec>")` or lze's `for_cat = "<spec>"`.

## init.lua generation (`modules/neovim/init/default.nix`)

- One init.lua, nothing `require`d from the config at startup: every source is inlined,
  each wrapped in `do ... end` with a `-- [[ path ]]` header. So a module never `return`s at
  its top level: that ends the whole init.lua (lze flush included). Guard with `if cond then ... end`.
- A `modules/<dir>/init.lua` is inlined **only** when a module declares
  `initLua.modules."<dir>"` (`moduleName ./.` gives that key). Not declared = not added.
  A declared key without an init.lua throws.
- `order` = `lib.mkOrder`, lower runs first, default 1000. Current: init 0, opts 10,
  nixInfo 100, lze 200, which-key 210, keymaps 220, colorscheme 250, icons 300,
  everything else 1000; then the lze flush at 50000 and the workspace file at 50100.
- Extra chunks: `initLua.content = lib.mkOrder <n> (config.nvim-lib.inlineLua ./x.lua);`
- The shipped init.lua may be compiled bytecode (`settings.compile_generated_lua`);
  `just render` prints the source.

## Lazy loading (lze)

`_G.lze` is lze with lzextras merged in. Lazy plugins: `specs.foo = { data = ...; lazy = true; }`
in nix, then in init.lua:

```lua
lze.load({ "foo", cmd = "Foo", after = function() require("foo").setup() end })
```

Every spec gets two defaults from its name (`vim.g.lze.injects`, `modules/neovim/lze/init.lua`),
so don't write them: `for_cat = "<name>"` (enabled iff the nix spec is enabled) and
`on_require = "<name>"` (loaded on `require("<name>")`; pin name = lua module name). Set them
only to use another value. `on_require` makes every spec lazy: one that must load at
startup sets `lazy = false`. Other custom handler: `auto_enable` (disabled when the
plugin is not installed by nix).

Startup batching: during init.lua `lze.load` only queues; `modules/neovim/lze/flush.lua` (order
50000, the end of init.lua) registers every spec in one call. So nothing at the top level of a
module may need a spec registered: no `require` of a lazy plugin, no `lze.trigger_load` (inside
autocmds / hooks is fine: they run after init.lua). `lazy = false` specs load at the flush.

Handlers: only `cmd`, `event`, `ft`, `on_require` (+ `for_cat`, `auto_enable`). lze deep-copies
every spec once per handler, so the unused `keys`, `colorscheme`, `dep_of`, `on_plugin` are
removed (`modules/neovim/lze/init.lua`); register one back there before using its field.

## Colorschemes (`modules/plugins/core/colorscheme`)

- `colorscheme` option: `lib.types.enum` of the subdir names, default `"tokyonight"`.
- Compiled by default (`compile_colorscheme = true`): the selected scheme's `init.lua` runs at
  build time in a headless nvim (its spec's plugin on the runtimepath, `nixInfo` stubbed with
  `info.colorscheme` + `info.<scheme>`), `_compile.lua` writes every highlight group to the
  config dir's `colors/neonix.lua`, and startup only runs `:colorscheme neonix` (order 250).
  The scheme plugin is installed lazy, never loaded. `compile_colorscheme = false`: the scheme's
  `init.lua` is inlined at order 250 instead.
- So a scheme's `init.lua` must only use what the build provides: its own plugin, `nixInfo`
  `info.colorscheme` / `info.<scheme>`. No other plugin is on the runtimepath there, and no
  lze: loading plugins would not help, the schemes only detect lazy.nvim / vim.pack plugins.
- Each scheme dir: `default.nix` with `lib.mkIf (config.colorscheme == "<dir>")` adding its spec
  (`lazy = config.compile_colorscheme;`), and an `init.lua` that calls `setup` +
  `vim.cmd.colorscheme`.
- New scheme: pin it, add a dir with those two files; the enum picks it up.
- Color / highlight overrides, any module, any scheme: `on_colors.<name> = "#rrggbb";` (the
  scheme's palette names) and `on_highlights.<Group> = { fg = "blue"; bold = true; };`
  (`fg`/`bg`/`sp` may name a palette color, dotted when nested: `"git.add"`; a name the active
  scheme lacks is dropped). Each scheme's init.lua applies them via nixInfo.
- Plugin highlights are automatic: `info.colorscheme.plugins` lists the repo name of every
  enabled spec (from `.tack/pins.lock.json`), and tokyonight's init.lua maps it to its plugin
  groups (`groups.plugins`, keyed by repo). Nothing to set in a plugin module. Force a tokyonight group with
  `info.tokyonight.plugins.<group> = true / false;`.

## Workspace (`modules/plugins/core/workspace`)

- The cwd's `.nvim.lua` is the workspace file. `nvim --workspace` (consumed by the wrapper,
  `runShell`): at startup only, the nearest one from the cwd upward (not above `~` for a cwd
  under it), its directory becoming the global cwd. Only that one: parents are never loaded. Plain lua using the normal API, plus six globals: `workspace` (`root`, `file`,
  `state`, `loaded`, `reload()`), `lsp` (`vim.lsp`, with `lsp.config` / `lsp.enable` recorded), `dap`
  (nvim-dap + `dap.config("<type>", configs)` and `dap.adapter("<name>", override)`, which do not
  load dap), `db` (`db.connection("mysql" | "postgres", conn)`: a dbab connection, typed per
  database; does not load dbab), `fmt` and `lint` (`fmt.<ft>` / `lint.<ft> = false | { names }`:
  what a save formats / lints for that filetype, instead of the nix formatters / linters; load
  neither conform nor nvim-lint).
- 'exrc' stays off: our loader runs the file only if it is trusted (`:trust`'s database, checked
  without a prompt: an untrusted file is just not run, the statusline shows it; a trusted
  file saved from nvim stays trusted) at init.lua order 50100, on `:WorkspaceReload` (<localleader>r) and when a global
  `:cd` leads to another file. Not in a headless session. An empty file only marks the root.
- Everything the file does is recorded in a journal and undone, last first, before it runs
  again. One tracker per kind of side effect, declared by the module that owns the feature:
  `workspace.trackers.<name> = ./_workspace.lua;` (a lua file returning `function(ws)`, API in
  `_core.lua`). Current: autocmd (+ `vim.schedule` / `defer_fn`), keymap, usercmd, options
  (+ `vim.g`), lsp, dap, db, fmt, lint, which-key.
- A call is the workspace's only when the nearest lua frame that is not neovim's runtime is the
  workspace file (or a callback it defined). What a plugin does when the file calls it is not
  recorded. A new kind of side effect (`vim.env`, highlights, ...) = a new tracker.
- Trackers and the core are read from the store (`dofile`) when a workspace file has to be run:
  nothing of it is in init.lua, and without a `.nvim.lua` startup only does a few stats.
- `:checkhealth workspace` (`just checkhealth workspace`): state + a self-test that runs a
  scratch workspace file through every tracker and checks that unloading puts everything back.
  Extend its scratch file with every new tracker. (Headless, the which-key checks are skipped:
  which-key only starts on VimEnter.)

## Pins (tack)

- Pins live in `.tack/pins.toml`, locked in `.tack/pins.lock.json`. No flake.lock.
- **Every plugin MUST be a tack pin**: never `pkgs.vimPlugins.<x>` as a spec's `data`. A plugin
  with a native part (rust / C lib, helper binary) gets a build step in its module, from the
  same pin (a binary goes on PATH with `runtimePkgs`): see `core/editing/blink/cmp` (rust lib linked
  into the plugin's `lib/` with `overrideAttrs` + `preInstall`), `core/editing/luasnip` (C lib).
  Only non-plugin artifacts come from nixpkgs (tools on PATH, the treesitter grammars).
- Plugins go in the `plugins` group: one `<name>.url` line added by hand under the single
  `[inputs.plugins]` table, then lock it:
  ```toml
  [inputs.plugins]
  foo.url = "gh:owner/foo.nvim"
  ```
  The table must stay last in the file: a line added under a later table would belong to that one.
  `tack update foo`. (`tack add plugins.foo ...` creates a quoted key outside the group: don't use it.)
- **A plugin pin MUST be named after its lua module**: `<name>.url` under `[inputs.plugins]` where
  `require("<name>")` is the plugin's top-level module (`lua/<name>/` or `lua/<name>.lua` in its
  repo), not the repo name. `nvim-tree/nvim-web-devicons` is `plugins.nvim-web-devicons`,
  `folke/tokyonight.nvim` is `plugins.tokyonight`. The name will be used to generate the
  `require` for lze (`on_require`) and lazydev, so a pin named anything else breaks them.
  Check the pinned source instead of guessing. A plugin with several top-level modules is
  named after the one its `setup` lives in.

## Workflow

- Enter the devshell (direnv `use flake`). Flakes only see tracked files: `git add -A`
  before `nix eval` / `nix build` (nvim_dev, bench and `just render` do this themselves).
- `nvim_dev [args]`: `nix run .#neovim-dev` from `test/`. `NVIM_DEV_VERBOSE=9 nvim_dev` writes a
  verbose log to `nvim_dev.log` (off by default: with `cmdheight=0` it blanks the statusline). Builds at run time, not at
  shell entry; edit
  `nvim_dev.nix` (any wrapper option, e.g. `profiler = true;`) and rerun.
- `nvim_dev_profile [args]`: `nvim_dev` with `NVIM_PROFILE=start`, recording from startup;
  `<leader>=p` stops and exports the trace. Needs `profiler = true;` in `nvim_dev.nix`.
- Inspect config without building:
  `nix eval .#packages.x86_64-linux.neovim.configuration.settings.cats`
  (any option lives under `.configuration`; `.wrap { ... }` merges an extra module).
- `just render`: print the generated init.lua.
- `just profile::startup`: `nvim_dev_profile` until UIEnter, then writes the trace to
  `<repo>/profile.json` (gitignored) and quits. Needs `profiler = true;` in `nvim_dev.nix`.
- `just profile::git [--bench] [--headless] [--repo PATH] ...` (`scripts/profile/git-ops`, scenario
  in `git-ops.lua`): neogit simulation in nvim_dev (init, stage, commit, branch, merge + conflict,
  stash, log, commit view; then a generated large repo; `--repo` adds a read only pass on a real
  one). Prints per step timings (trigger -> status buffer up to date, git processes, refreshes),
  trace in `<repo>/profile-git.json` unless `--bench`. Prompts are stubbed (no picker cost).
- `just bench::startup`: startup benchmark. The pre-commit hook updates README.md with it;
  `SKIP_BENCH=1` skips.
- Don't launch nvim from an agent shell; verify with `nix eval` / `nix build`.

## Skills (`.pi/skills/`)

- `add-plugin`: load `.pi/skills/add-plugin/SKILL.md` whenever adding a plugin, colorscheme,
  or a plugin's runtime tool. It covers the tack pin, start vs lazy `default.nix` templates
  (deps, `runtimePkgs`, `mkIf` for optional features), the `init.lua` templates (`setup` /
  `lze.load`), the colorscheme variant, eval/build verification and a checklist.
- The spec name = pin name = lua module name = pack dir name (`pack/*/start/<name>`), so lze,
  `packadd` and `require` all use the same name (see "Pins (tack)").
- Keep the skill in sync with this file: when a pattern here changes (new order slot,
  helper, category dir), update the skill too.

## Conventions

- **Every keymap MUST go through which-key**: `wk.add({ { lhs, rhs, mode = ..., desc = ... } })`.
  Never `vim.keymap.set` / `nvim_set_keymap` / `nvim_buf_set_keymap` directly. Always give a
  `desc`; use `group` entries for prefixes and `buffer = <buf>` for buffer-local maps. `wk`
  is a global from `plugins/core/keymaps/which-key` (order 210), so modules using it must
  run after it (any order > 210). which-key itself is lazy: `wk.add` calls are stored and
  applied on DeferredUIEnter, so no keymap exists before that. Plugin-internal keymap tables (e.g. fyler's `mappings` setup
  option) are fine: they are not global mappings.

- LSP: no runtime `vim.lsp.config` (only exception: `lsp.config` in a workspace file, see
  "Workspace"). A language module declares
  `lsp.servers.<name> = { package = pkgs.foo-ls; config = { settings = ...; }; };`
  (`<name>` = nvim-lspconfig's `lsp/<name>.lua`; lua code via `lib.generators.mkLuaInline`).
- Formatters: same pattern, no runtime `formatters_by_ft`. A language module declares
  `format.formatters.<name> = { package = pkgs.foo; filetypes = [ "<ft>" ]; };`
  (`<name>` = conform's `lua/conform/formatters/<name>.lua`; `priority` orders a filetype's
  formatters, `config` = `conform.formatters.<name>` overrides).
- Linters: same pattern, `lint.linters.<name> = { package = pkgs.foo; filetypes = [ "<ft>" ]; };`
  (`<name>` = nvim-lint's `lua/lint/linters/<name>.lua`; `config` is merged into its definition).
- Treesitter grammars: same idea, `treesitter.grammars = [ "<lang>" ];` in the language module
  (nvim-treesitter names; their `requires` come along).
- Debug adapters: same pattern, `dap.adapters.<name> = { config = ...; packages = [ pkgs.foo ]; };`
  (`<name>` = the `type` of a dap configuration; `config` is a table or a lua function through
  `mkLuaInline`; `aliases` for other names). Defaults for the workspace debug configurations of
  that type (`dap.config`): `workspace.dap.enrichers.<name> = ./_workspace_dap.lua;`. Their LuaLS
  type (what `dap.config("<name>", ...)` completes in a `.nvim.lua`):
  `workspace.dap.types.<name> = { class = "dap.<Name>Configuration"; meta = ./_workspace_dap.lua; };`
  (the class, `: workspace.dap.Config`, declared at the top of the enricher or a `---@meta` file).
- Test adapters: same pattern, `neotest.adapters.<name> = { config = { ... }; };` (`<name>` =
  the adapter's lua module = its pin; `config` is passed to the adapter, `packages` go on PATH).
- A part of the config the agent must know to *use* it from another project (writing a
  `.nvim.lua`, ...) gets a pi skill: `agents.skills.<name> = { source = ./SKILL.md; files = { ... }; };`
  (`neovim/agents`; frontmatter `name` = `<name>`). Type files go in as `files`, live state is
  read through the `nvim_*` tools, project tools come from the project's flake (direnv): no
  lists of what the build has. Other modules add their files to it (`database` -> `types/db.lua`).
- Generated runtime files go in the config dir with `configFiles."<rel path>" = <path>;`
  (`modules/neovim/init`).
- LuaLS libraries that are not plugins (type definitions): `lazydev.libraries = [ { path = ...;
  files = [ ... ]; } ];` (`ft/lua/lazydev`).
- A global set by the config itself (`wk`, `lze`, `nixInfo`, `heirline`): its type goes in the
  module's `_meta.lua` (`---@meta`, never run), added as such a library triggered by the global's
  name (`words`, through `pkgs.writeTextDir "lua/meta/<name>.lua"`). Its second line is
  `---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field`: in
  this repo LuaLS sees the file twice (workspace + its store copy as a library), so every
  definition would be flagged as a duplicate. Same for a `workspace.dap.types` meta file.

- Plugins are lazydev libraries automatically (`require("<pin name>")`). A plugin that sets a
  global, or is used without a `require`, adds trigger words on its spec:
  `specs.foo.lazydev.words = [ "foo_global" ];` (also `mods`, `files`; `enable = false` opts out).

- Every `default.nix` starts with a comment explaining what the module does and its order.
- Lua: tabs, stylua defaults. Nix: alejandra style.
- Keep modules small and self-contained; one feature per directory.
