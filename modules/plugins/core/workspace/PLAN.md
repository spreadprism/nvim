# Workspace: design

Implemented (see "Status" at the end for what was verified and what differs from the first plan).

A workspace is a directory with a `.nvim.lua`: plain lua, trusted through neovim's trust
database, configuring nvim for the project with the same APIs as anywhere else (`lsp.config`,
`dap.config`, autocmds, keymaps, options). Our own loader runs the nearest one and records every
side effect, so a reload undoes them before running the file again: saving + reloading never
stacks a second dap config or leaves a stale lsp setting. Replaces the old config's
`internal/workspace` + exrc.nvim (`~/workspace/nvim`).

## Vision

`.nvim.lua`:

```lua
lsp.config("gopls", {
	root_dir = workspace.root,
})

dap.config("go", {
	{ name = "foobar", program = vim.fs.joinpath(workspace.root, "cmd", "foobar") },
})

vim.api.nvim_create_autocmd("BufWritePost", { pattern = "*.sql", callback = function() ... end })
wk.add({ { "<localleader>m", "<cmd>make<cr>", desc = "Make" } })
vim.o.makeprg = "just"
```

- `workspace`: what nvim knows about the workspace. `workspace.root` is the directory of the
  loaded `.nvim.lua` (also inside the callbacks it defines).
- `lsp`: `vim.lsp`, with `lsp.config` / `lsp.enable` recorded.
- `dap`: nvim-dap, with `dap.config(type, configs)` added; does not load dap until needed.
- Everything else (autocmds, keymaps, global options, user commands) is the normal API: a
  tracker records it.
- On reload, every recorded side effect is undone (lsp configs and dap configs back to their
  defaults, autocmds deleted, keymaps and options restored), then the file runs again.

## Decisions

| # | Question | Decision |
|---|----------|----------|
| 1 | Loader | Our own, at startup and on reload. `'exrc'` stays off (else neovim runs the file a second time); trust still `:trust`'s database, checked without `vim.secure.read()`'s prompt |
| 2 | Per-workspace LSP settings | `lsp.config`: runtime `vim.lsp.config`, only from workspaces |
| 3 | Undo on reload | Automatic, through one tracker per kind of side effect (pluggable) |
| 4 | Workspace list / picker | None for now (no workspaces.nvim, no registry) |
| 5 | Databases | Dropped for now (no database plugin in this config) |
| 6 | Trust | Built-in trust database. A trusted file saved from nvim stays trusted (re-trusted on `BufWritePost`); a new, never trusted or externally changed one needs `:trust` |
| 7 | `workspace.root` | The directory of the loaded `.nvim.lua` |
| 8 | Old `workspace:ctx()` API | Not kept, no compatibility shim: the existing files get rewritten |
| 9 | Buffer / window-local options | Not tracked: a `vim.log.levels.WARN` notification when a file sets one alone (`vim.bo`, `:setlocal`) |
| 10 | Which files | The cwd's `.nvim.lua`; at startup with `nvim --workspace` the first one from the cwd up to `~`: one workspace file, parents never loaded |

## What neovim 0.12 provides

From `:h 'exrc'`, `:h :trust`, `:h vim.secure`, `:h OptionSet`, `runtime/lua/vim/_core/exrc.lua`:

- `'exrc'` (default off) runs every `.nvim.lua` / `.nvimrc` / `.exrc` from the cwd upward at
  startup, with no hook around each file and no reload. We keep it off and reuse its pieces:
  `vim.fs.find(names, { upward = true, limit = math.huge })`, `vim.secure.read()`,
  `loadstring(content, "@" .. path)` (about 20 lines in `_core/exrc.lua`).
- `vim.secure.read()`: returns the content only if its hash is in
  `$XDG_STATE_HOME/nvim/trust`. Untrusted: the prompt offers (v)iew / (d)eny / (i)gnore, then
  `:trust` in the viewed buffer. Any edit changes the hash: untrusted again.
- `OptionSet` is not triggered during startup (hence the options diff, below).
- A function's file: `debug.getinfo(fn_or_level, "S").source` (`@<path>`).

## Design

### Journal

One journal for the loaded workspace file: a list of undo functions, in the order the side
effects happened. Unload = run them in reverse, then empty it.

### Windows: when the trackers are active

The trackers replace API functions (`vim.api.nvim_create_autocmd`, `nvim_set_keymap`, ...) by
wrappers, only while workspace code runs, so nothing else pays for them:

- around the file the loader runs (startup and reload): exact, our loader owns the call.
- around the callbacks the workspace file defined (autocmd callbacks, keymap and command
  functions, scheduled functions): wrapped when recorded, they open a window while they run.

### Attribution: is this call workspace code?

Inside a window, a wrapper records a call only when the **nearest lua frame that is not
neovim's runtime, C, or the workspace code itself is the workspace file**
(`debug.getinfo(level, "S").source == "@<path>"`). So:

- `vim.keymap.set(...)` in the file, or in a callback it defined: recorded (`vim/keymap.lua`
  between the two is runtime, skipped).
- a plugin the file calls (`require("foo").setup()`, a picker opened from a workspace keymap):
  **not** recorded. Its autocmds and keymaps are its own; undoing them on reload would break it.
  This is narrower than the first plan ("any frame above is the file"), on purpose.
- a helper module the file `require`s is not the file either: side effects to undo have to be
  made from the `.nvim.lua` itself.
- `ws.as_workspace(fn, ...)` forces attribution for a call (which-key's `add`, below).

Verified by the self-test, through an autocmd callback run by `nvim_exec_autocmds` (C),
`pcall` and `vim.schedule`.

### Trackers (one per kind of side effect)

A tracker is a lua file returning `function(ws)`; `ws` (`_core.lua`) gives it:

- `ws.patch(tbl, key, function(orig) return wrapper end)`: replace `tbl[key]` while a window is
  open.
- `ws.is_workspace()`: whether the caller of the wrapper is the workspace file.
- `ws.undo(fn)` / `ws.record(fn)`: add an undo function to the journal (`record`: only if the
  caller is the workspace file).
- `ws.wrap(fn)`: wrap a callback so its execution opens a window.
- `ws.as_workspace(fn, ...)`: run `fn` as workspace code.
- `ws.around_file(before, after)`, `ws.after_load(fn)`: hooks around the file, and once a
  (re)load is over.
- `ws.global(name, value)`: expose a global (`lsp`, `dap`).

Declared in nix by the module that owns the feature (like `dap.adapters`):
`workspace.trackers.<name> = ./_workspace.lua;`, passed to lua as store paths and read when the
core loads.

| Tracker | Declared by | Records | Undo |
|---------|-------------|---------|------|
| `autocmd` | `core/workspace` | `nvim_create_autocmd`, `nvim_create_augroup` (new groups only); wraps `vim.schedule` / `vim.defer_fn` callbacks | delete the autocmd / the group |
| `keymap` | `core/workspace` | `nvim_set_keymap` / `nvim_buf_set_keymap` (so `vim.keymap.set` too), and the mapping replaced | delete, put the replaced mapping back |
| `usercmd` | `core/workspace` | `nvim_create_user_command` (+ buffer variant) | delete (a replaced command is not put back) |
| `options` | `core/workspace` | global options: snapshot before the file, diff after; `vim.g.x = v` | previous values |
| `lsp` | `diagnostics/lsp` | `lsp.config(name, cfg)` / `lsp.config[name] = cfg` (the previous raw entry), `lsp.enable` | put the entry back / the previous enabled state; restart the clients of the changed servers once per (re)load |
| `dap` | `debugging/dap` | `dap.config(type, configs)` | remove those configurations; terminate a session started from one |
| `which-key` | `core/keymaps/which-key` | `wk.add`: applied through which-key's real `add` as workspace code (the keymap tracker records the keymaps) | remove its entries from which-key; cancel it if not applied yet |

Notes:

- `options` is a diff, not a wrapper: options are set through too many paths and `OptionSet`
  misses startup. It runs around the file only: an option set later from a callback is not
  undone.
- Buffer / window-local values (decision 9): compared on the current buffer / window. Changed
  together with the global value (`vim.o.x`, `:set`): undone with it. Changed alone (`vim.bo.x`,
  `:setlocal`): left, with a warning once per option.
- which-key starts in two steps (`setup`, then on the next tick it applies the queued specs): a
  workspace spec is applied after that, so it wins over the config's keymaps. Before
  which-key is loaded (startup) it waits in the `wk` stub's queue (`wk.on_load`).
- New kinds later (`vim.env`, signs, highlights, `lze.load`) are new trackers.

### `lsp`

`vim.lsp` behind a proxy: only `config` and `enable` are ours, the rest is forwarded, so
`vim.lsp` is not loaded until the file uses it. The one place with a runtime `vim.lsp.config`.
`vim.lsp.config(...)` called directly is not recorded.

### `dap.config(type, configs)`

- `dap` is a proxy: `dap.config` is ours, any other field does `require("dap")` (loads it).
- `dap.config` only stores. The configurations reach nvim-dap through a
  `dap.providers.configs.workspace` provider (installed on `User DapSetup`), and get their
  defaults when dap asks for them: `type`, `request = "launch"`, `cwd = workspace.root`, then
  the enricher of their type (aliases resolved: `delve` -> `go`).
- Enrichers: `workspace.dap.enrichers.<type> = ./_workspace_dap.lua;` in the language module
  (`function(config, root)` -> a configuration or a list).
- `dap.adapter("<name>", override)`: overrides an adapter while the workspace is loaded (a
  table is merged into it, or into what a function adapter resolves to; a function replaces
  it), for the name and its nix aliases. The overridden names leave `dap.adapters`' own keys
  for a metatable (reads resolve base + overrides, writes set the base), so an adapter a plugin
  registers later is overridden all the same; unload puts the last registered base back.
- Types: `workspace.dap.types.<type> = { class; meta; }` in the language module. The library of
  `.nvim.lua` buffers gets each `meta` file and a generated `dap.config` with one `---@overload`
  per type and adapter alias, so `dap.config("rust", { ... })` completes
  `dap.RustConfiguration` (go: `dap.GoConfiguration`, also for `delve`; python:
  `dap.PythonConfiguration`).
  - go (`ft/go`): `mode = "exec"`, `outputMode = "remote"`; a `program` that is a main package
    is built by an overseer `preLaunchTask` into `<root>/dist/<profile>/<package>`.
  - rust (`ft/rust/rustaceanvim`): `pack` / `profile` -> `cargo build -p <pack>` as an overseer
    `preLaunchTask`, `program = target/<profile>/<pack>`. rustaceanvim only registers its adapter
    for its own debuggables, so the module declares `dap.adapters.rust` (the same codelldb).
  - python: none (dap-python's adapter; `include_configs = false` stays).

## Loader

- **Find** (decision 10): the `.nvim.lua` of the global cwd. With `nvim --workspace` (the
  wrapper turns it into `--cmd 'let g:workspace_search_up = v:true'`: nvim rejects unknown
  flags), the startup load only (`_startup.lua`, which clears the variable; later `:cd`s and
  reloads look in the cwd) takes the first one from the cwd upward instead (a `fs_stat` per directory: it runs at
  startup); for a cwd under `~`, `~` is the last directory looked at. Its directory is
  `workspace.root`, and becomes the global cwd (`:cd`, before the file runs; the `DirChanged`
  it fires finds the same file: no reload). `.nvimrc` / `.exrc` are
  not supported.
- **Empty file**: only marks the root; the core is not loaded.
- **Run**: trusted (`:trust` database + hash, no prompt) or not run, state `untrusted`, then
  `loadstring(content, "@" .. path)` under `xpcall` inside its window. An error is notified;
  what ran before it stays in the journal, undone by the next unload.
- **Startup**: a chunk at init.lua order 50100, right after the lze flush (50000): in a
  `.nvim.lua`, `lze.load` registers directly, `wk.add` waits for which-key, dap is not loaded.
  Skipped with `--headless` (scripts and `:checkhealth` stay free of project code).
- **Unload**: the journal in reverse. **Reload** = unload + load, then the `after_load` hooks
  (lsp restart).

Triggers:

- Global `DirChanged`: reload, scheduled, only if the workspace file is another one (or none).
  The stop of the servers rooted in the previous cwd stays in `diagnostics/lsp/init.lua`: it
  also has to happen without any workspace file.
- Saving a `.nvim.lua` (decision 6): `BufWritePre` checks whether the file on disk is trusted
  (trust database + hash, no prompt); if it was, `BufWritePost` trusts the new content. If it
  was not and it is the loaded workspace file, the state becomes `untrusted`. No reload on save.
- `:WorkspaceReload` (<localleader>r, buffer-local to `.nvim.lua` files): unload + load, also for the same file. Silent: the result is
  `workspace.state` (`User WorkspaceState`), shown by the statusline icon
  (`ui/heirline/statusline/components/workspace.lua`); an error in the file is notified.
- `:WorkspaceTrust` (<localleader>t in a `.nvim.lua` buffer): trust the `.nvim.lua` of the current
  buffer (saved), else the cwd's workspace file; if it is the cwd's, run it.
- `:WorkspaceUntrust` (<localleader>u): remove it from the trust database (not deny); if it is
  the cwd's, undo what it did, state `untrusted`.
- `:WorkspaceInfo`: `vim.notify` the state and the workspace file (or the global cwd when there
  is none); WARN when `untrusted`, ERROR when `failed`, INFO otherwise.
- <leader>ww (group <leader>w, shared with direnv's <leader>we): open the nearest `.nvim.lua` from the buffer's
  directory up to the global cwd (never above it), else a new one in the cwd.

## Module layout

`modules/plugins/core/workspace/`:

- `default.nix`: the `workspace.trackers` / `workspace.dap.enrichers` / `workspace.dap.types` options (store paths in
  `info.workspace`), the core trackers, the health file, the LuaLS library, the two init.lua
  chunks.
- `init.lua` (order 1000): the `workspace` global (`root`, `file`, `loaded`, `reload`), the
  triggers, the keymaps, `:WorkspaceReload`.
- `_startup.lua` (order 50100): `workspace.reload()`.
- `_core.lua`: journal, attribution, windows, `ws.*`, the loader, the sandbox of the self-test.
- `_tracker_{autocmd,keymap,usercmd,options}.lua`: the core trackers.
- `_health.lua` -> `lua/workspace/health.lua`: `:checkhealth workspace`.
- `_meta.lua`: LuaLS types of `workspace`, `lsp`, `dap.config`, a lazydev library for
  `.nvim.lua` buffers (`lazydev.libraries`, `ft/lua/lazydev`).
- Elsewhere: `diagnostics/lsp/_workspace.lua`, `debugging/dap/_workspace.lua`,
  `core/keymaps/which-key/_workspace.lua`, `ft/go/_workspace_dap.lua`,
  `ft/rust/rustaceanvim/_workspace_dap.lua`.

## Out of scope for now

From the old `switch.lua` routine: direnv / devenv re-export, buffer migration to the new tree,
overseer task disposal, worktrunk integration, `User WorkspaceEnter`. Also: workspace registry /
picker (decision 4), databases (decision 5), `source_workspace` (monorepo subdirectories),
`.nvimrc` / `.exrc`, undoing buffer / window-local options set alone (decision 9) and global
options set from callbacks.

## Status

Verified:

- `nix build .#neovim`; the generated init.lua has the module once and the startup chunk after
  the lze flush, no tracker inlined.
- `just checkhealth workspace` (headless): a scratch workspace file through the core and the
  autocmd, keymap, usercmd, options / `vim.g`, lsp and dap trackers; unloading puts everything
  back; a function the file calls that is not the file is not recorded.

Not verified yet (needs a real session, `nvim_dev` in `test/` with `test/.nvim.lua`):

- the startup load, an untrusted file (not run, no prompt), `:WorkspaceReload`, a global `:cd` in and out, the
  save notification, the two keymaps;
- the which-key tracker (`:checkhealth workspace` checks it there: which-key only starts on
  VimEnter, after a headless `+checkhealth`);
- the LSP restart after a reload, the go / rust enrichers and `<F5>` on a workspace
  configuration, the local option warning.

Left to do (decision 8): the files written for the old API still call `workspace:ctx()`:
`~/workspace/AOC_2026/.nvim.lua`, `~/workspace/nvim/.nvim.lua` and its `test/{go,python,rust}`.
They belong to other repos and the old config still reads them, so they were not touched.
