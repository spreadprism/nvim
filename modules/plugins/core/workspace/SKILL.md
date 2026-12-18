---
name: neovim-workspace
description: Write or update a project's `.nvim.lua`, the workspace file of the user's neovim - per-project LSP settings, debug configurations (go, rust, python, ...), database connections, project keymaps, commands and tasks. Use when the user says "setup workspace", "add a debug config", "configure gopls / the LSP for this project", "add a db connection", or mentions `.nvim.lua`, `dap.config`, `lsp.config`, `db.connection`, or changes the workspace module itself (trackers, `ws.*`).
---

# workspace: per-project config from `.nvim.lua`

The project's `.nvim.lua` is the **workspace file**: plain lua that configures the user's neovim
for that project, run by the config's own loader (not `'exrc'`). Everything it does is recorded
and **undone before it runs again**.

Files next to this one:

- `types/`: the LuaLS types of the globals: `workspace.lua` (`workspace`, `lsp`, `dap`,
  `workspace.dap.Config`), `dap/<type>.lua` (fields per debug type), `db.lua` (connections),
  `fmt.lua` / `lint.lua` (formatters on save / linters on write).
- `example.nvim.lua`: a complete workspace file (the config's test sandbox).

## "setup workspace": the workflow

1. **Current state**, from the user's neovim (read-only tools, context socket):
   - `nvim_plugins` `name: "workspace"`: `state` (`none | untrusted | running | failed |
     loaded`), `root`, `file`. An existing `.nvim.lua` is edited, never replaced wholesale.
   - `nvim_plugins` `name: "lsp"`: the servers running and their `root_dir` (wrong root =
     a `root_dir` / `root_markers` to set), `name: "dap"`: sessions and breakpoints.
   - `nvim_context`: neovim's cwd. The file goes in the project root (`<root>/.nvim.lua`),
     normally that cwd.
2. **The project**: languages, entry points (`main` packages, binaries, scripts), test layout,
   build tool (`justfile`, `Makefile`, `go.mod`, `Cargo.toml`, `pyproject.toml`),
   `compose.yaml` / `.env` for databases, and what `flake.nix` / `.envrc` already provide.
3. **Write the three files** of a workspace, all in the project root. Setting up a workspace
   means all three: do not stop at `.nvim.lua` and leave the rest as a suggestion.
   - `flake.nix`: a devShell with the project's toolchain **and** the tools neovim uses for
     its languages: language servers, formatters / linters, debug adapter (see "Tools"
     below). Existing one: extend its `packages`, never replace it.
   - `.envrc`: `use flake` (plus what the project's env needs). Existing one: make sure it
     has `use flake`. Without it, the env is a parent directory's `.envrc` (or none), not
     this project's: never rely on that.
   - `.nvim.lua`: only what the project needs: debug configurations for its real entry
     points, LSP settings that differ from the defaults (build tags, env, root), connections
     that exist. Paths from `workspace.root`, secrets from `vim.env` / files, never
     hard-coded when the project already has them in an `.env` / `.envrc` (direnv's env is
     in `vim.env`).
4. **Hand over**: `direnv allow` in the project (a new or changed `.envrc` is blocked until
   then), and the workspace file is not trusted yet, so it does not run. Tell the user to open it and
   `:WorkspaceTrust` (`<localleader>t` in the buffer), or `:WorkspaceReload` (`<localleader>r`)
   if it was already trusted and saved from neovim. Then check `nvim_plugins` `workspace`:
   `loaded`, or `failed` (the error was notified in neovim: ask for it).
   You cannot run it yourself: never headless (it is skipped), never through neovim's socket.

## Lifecycle

- **Found**: `<global cwd>/.nvim.lua` only. With `nvim --workspace` (startup only), the nearest
  one from the cwd upward (never above `~` for a cwd under it), and its directory becomes the
  global cwd. Parents are never loaded on top of a child.
- **Run** if trusted (`:trust` database, hash of the file on disk), with no prompt. Untrusted =
  not run, `workspace.state = "untrusted"`, the statusline shows it.
- **Empty file** = root marker only: `state = "loaded"`, nothing run.
- **Reloaded** (unload, then run) on `:WorkspaceReload`, `:WorkspaceTrust`, and a global `:cd`
  leading to another file (`:tcd` / `:lcd` never change workspace).
- **Headless**: never run (scripts and `:checkhealth` stay project-free). So you cannot verify a
  `.nvim.lua` with `nvim --headless`: the user trusts / reloads it, `nvim_plugins` shows the
  result.
- **Errors**: notified; `state = "failed"`; what ran before the error stays in the journal and
  is undone by the next unload.
- Every state change fires `User WorkspaceState`.

States: `none | untrusted | running | failed | loaded` (`types/workspace.lua`).

Commands / keymaps: `:WorkspaceReload`, `:WorkspaceTrust`, `:WorkspaceUntrust` (removes from the
trust db and undoes), `:WorkspaceInfo`; `<leader>ww` opens the file; in a `.nvim.lua` buffer
`<localleader>r` / `t` / `u` = reload / trust / untrust. Saving a trusted file from nvim keeps it
trusted; editing it elsewhere un-trusts it.

## Writing a workspace file

Normal neovim API, plus these globals (types in `types/`; in neovim, a `.nvim.lua` buffer
completes them):

```lua
-- workspace: read-only state
workspace.root   -- directory of the file (use it instead of the cwd for paths)
workspace.file   -- <root>/.nvim.lua

-- lsp = vim.lsp; lsp.config / lsp.enable are undone on unload, changed servers restarted
lsp.config("gopls", { settings = { gopls = { buildFlags = { "-tags=integration" } } } })

-- dap = nvim-dap (loaded lazily), plus two workspace-only functions that do NOT load dap:
dap.config("go", { { name = "server", program = vim.fs.joinpath(workspace.root, "cmd/server") } })
dap.adapter("go", { executable = { args = { "dap", "-l", "127.0.0.1:${port}", "--log" } } })

-- db: a database workbench connection (does not load the workbench)
db.connection("postgres", { name = "local", username = "postgres", password = "postgres" })

-- fmt: what a save formats, by filetype (conform names), instead of the config's
fmt.java = false                      -- no formatting on save at all
fmt.java = { "google-java-format" }   -- these, and no LSP formatting
fmt.java = {}                         -- the LSP formatter (if a client can), then "*"
fmt["*"] = false                      -- no trim_whitespace anywhere

-- lint: what a write lints, by filetype (nvim-lint names), instead of the config's
lint.java = false                     -- no linting at all
lint.java = { "checkstyle" }          -- these instead

-- wk: keymaps, as everywhere in this config
wk.add({ { "<localleader>x", "<cmd>Something<cr>", desc = "..." } })
```

Automatically undone on unload (one tracker each):

| side effect                                                        | undo                                            |
| ------------------------------------------------------------------ | ----------------------------------------------- |
| `nvim_create_autocmd` / `nvim_create_augroup`                      | deleted (a pre-existing augroup is kept)        |
| keymaps (`vim.keymap.set`, the API, `wk.add`)                      | deleted, the replaced mapping put back          |
| `nvim_create_user_command` / `nvim_buf_create_user_command`        | deleted (a replaced command is **not** restored) |
| global options (`vim.o`, `vim.opt`, `:set`) and `vim.g`            | previous value restored                         |
| `lsp.config` / `lsp.enable`                                        | restored, servers restarted                     |
| `dap.config` / `dap.adapter`                                       | configurations removed, adapter override dropped |
| `db.connection`                                                    | connection removed                              |
| `fmt.<ft> = ...` / `lint.<ft> = ...`                               | previous value put back                         |

Callbacks the file defines (autocmd callbacks, user command functions, `vim.schedule`,
`vim.defer_fn`) run "as workspace code": what they create is recorded too.

Rules and gotchas:

- **Not tracked = not undone.** `vim.env`, highlights, `vim.bo` / `vim.wo` / `:setlocal`
  alone (reported, left as is), options set later from a callback (options are diffed only
  around the file run), signs, timers via `vim.uv`, globals assigned with `_G.x = ...`.
  Need one of these undone? That is a new tracker in the config (below): tell the user rather
  than working around it in the file.
- **Attribution**: a call counts only if the nearest non-runtime lua frame is the workspace
  file (or a callback it defined). Side effects of a plugin or a `require`d module the file calls
  are that code's own and are **not** undone. Call the API from the file itself.
- Use `workspace.root` for paths; the cwd may be a `:tcd` / `:lcd` elsewhere.
- LSP: the config enables the common servers (`nvim_plugins` `lsp` shows those running);
  `lsp.config("<name>", ...)` merges project settings into one. Any other server works too,
  `lsp.config` + `lsp.enable("<name>")`, but the config only ships the files of its own
  servers, so give the full config: `cmd`, `filetypes`, `root_markers` (take them from
  nvim-lspconfig's `lsp/<name>.lua`). rust-analyzer is rustaceanvim's: settings go in
  `vim.g.rustaceanvim = { server = { default_settings = { ["rust-analyzer"] = { ... } } } }`.
- `dap.config(type, configs)`: `go` (alias `delve`), `rust`, `python` have their fields in
  `types/dap/<type>.lua`; another adapter needs a `dap.adapter(...)` first. Defaults:
  `request = "launch"`, `cwd = workspace.root`, then the type's enricher (e.g. `go` builds a
  main package into `<root>/dist/<profile>/` through an overseer `preLaunchTask`: give
  `program` the package directory, not a binary). Fields per type: `types/dap/<type>.lua`.
- `db.connection(type, conn)`: `postgres`, `mysql` / `mariadb`, `sqlite` (path from the root),
  `url`; fields in `types/db.lua`. Passwords from `vim.env` when the project has an `.env`.
- `fmt`: on save, a filetype runs its own formatters, or the LSP formatter when it has
  none, then the `"*"` ones (trim_whitespace). A name must be a conform formatter whose
  command is on PATH (the devShell): one that is missing is warned about on save.
- `lint`: on write, a filetype's own linters, then the `"*"` ones. Names are nvim-lint
  linters (`lua/lint/linters/<name>.lua`), their command on PATH (the devShell). The
  diagnostics of a linter an override stops are cleared on the next write.
- **Tools** (the toolchain, language servers, formatters / linters, a debug adapter, a CLI
  the file calls): from the project's devShell, not the neovim config. The config ships
  defaults for its languages (e.g. ty + ruff for python, gopls, ...), but only as a
  fallback: the wrapper's PATH additions are suffixed, so the devShell's binary wins, pinned
  with the project and usable from its shell / CI too. So put them in the devShell's
  `packages` even when neovim already has them (`lsp.servers.<name>.package` in
  `modules/plugins/ft/<lang>/` of this config says which server a language uses). neovim
  applies the `.envrc`'s env to `vim.env` itself (`PATH` included, reloaded when `flake.nix`
  changes), so the servers it starts find the binary.
- Top-level `require` of a lazy plugin is fine here (the file runs after the lze flush), but it
  loads that plugin at startup: prefer doing it inside commands / keymaps / autocmds.
- Example: `example.nvim.lua` next to this file (`test/.nvim.lua` of the config repo).

## Extending (in the config repo, nvim.nix-wrapper)

Only when changing the module itself, in `modules/plugins/core/workspace/` of
`~/workspace/nvim.nix-wrapper` (its root `AGENTS.md` applies). Not for writing a `.nvim.lua`.

### Files

| file                 | what                                                                                                   | when                         |
| -------------------- | ------------------------------------------------------------------------------------------------------ | ---------------------------- |
| `default.nix`        | options (`workspace.trackers`, `workspace.dap.{enrichers,types}`), `--workspace` flag, LuaLS library | build                        |
| `init.lua`           | `workspace` global, trust check, triggers (`DirChanged`, writes), commands, keymaps                    | init.lua order 1000          |
| `_startup.lua`       | first load (`workspace.reload(false, up)`), skipped when headless                                      | order 50100, after lze flush |
| `_core.lua`          | journal, patch windows, attribution, loader; tracker API (`ws`)                                        | `dofile`d on first real run  |
| `_tracker_*.lua`     | autocmd (+ `vim.schedule` / `defer_fn`), keymap, options (+ `vim.g`), usercmd                          | loaded by the core           |
| `_health.lua`        | `:checkhealth workspace`: state + self-test                                                            | on demand                    |
| `_meta.lua`          | LuaLS types of `workspace`, `lsp`, `dap` for `.nvim.lua` buffers (`---@meta`, never run)               | lazydev                      |

Trackers owned by other modules (each declared with `workspace.trackers.<name>`):
`lsp` (`diagnostics/lsp/_workspace.lua`), `dap` (`debugging/dap/_workspace.lua`),
`db` (`database/_workspace.lua`), `fmt` (`core/editing/conform/_workspace.lua`),
`lint` (`diagnostics/lint/_workspace.lua`),
`which-key` (`core/keymaps/which-key/_workspace.lua`).

### A new kind of side effect = a new tracker

Put it in the module that owns the feature, not here:

```nix
# modules/plugins/<feature>/default.nix
workspace.trackers.<name> = ./_workspace.lua;
```

```lua
-- modules/plugins/<feature>/_workspace.lua
-- Workspace tracker (plugins/core/workspace): <what it records and how it is undone>
---@param ws WorkspaceTracker
return function(ws)
	ws.patch(vim.api, "nvim_set_hl", function(orig)
		return function(ns, name, val)
			if not ws.is_workspace() then
				return orig(ns, name, val)
			end
			local old = vim.api.nvim_get_hl(ns, { name = name, link = true })
			orig(ns, name, val)
			ws.undo(function()
				orig(ns, name, old)
			end)
		end
	end)
end
```

Tracker API (`_core.lua`, `ws`):

- `ws.patch(tbl, key, make)`: `tbl[key] = make(orig)` **only while a window is open** (the file
  runs, or a wrapped callback). Outside, the original is in place: zero cost.
- `ws.is_workspace()`: the caller is the workspace file (attribution). Always check it first
  and pass through otherwise.
- `ws.undo(fn)`: push an undo unconditionally; `ws.record(fn)`: only if attributed.
- `ws.wrap(fn)`: wrap a callback the file hands over, so it runs in a window.
- `ws.as_workspace(fn, ...)`: run code as if it were the file (which-key uses it so the keymap
  tracker records the keymaps which-key creates).
- `ws.around_file(before, after)`: hooks around the file run (the options tracker diffs here).
- `ws.after_load(fn)`: once a (re)load is over (lsp restarts dirty servers here).
- `ws.global(name, value)`: expose a global to the file (`lsp`, `dap`, `db`).
- `ws.ft_overrides(name, overrides, what)`: a global of per-filetype overrides
  (`<name>.<ft> = false | { ... }`, validated, each assignment undone) stored in `overrides`,
  read by the feature when it runs (`fmt`, `lint`).
- `ws.notify(msg, level)`.

Undos run last-first and inside `pcall`: write them to tolerate the thing being gone already.

When adding a tracker, also:

1. Add the skill's view of it: `agents.skills.neovim-workspace.files."types/<x>.lua"` for a
   new global's types (see `database/default.nix`), and a line in the tables above.
2. Extend `SCRATCH` and the checks in `_health.lua` (created while loaded, gone after unload).
3. Type any new global for `.nvim.lua` buffers (a `---@meta` file as a lazydev library with
   `files = [ ".nvim.lua" ]`, like `default.nix` and `database/_meta.lua`).
4. Update the tracker list in the root `AGENTS.md` ("Workspace" section).

### Debug configuration defaults / types per adapter

```nix
workspace.dap.enrichers.<type> = ./_workspace_dap.lua;   # returns function(config, root) -> config | config[]
workspace.dap.types.<type> = { class = "dap.<Name>Configuration"; meta = ./_workspace_dap.lua; };
```

The class extends `workspace.dap.Config` and must carry the
`---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field` line.
Adapter aliases (`dap.adapters.<name>.aliases`) get the same overload. See `ft/go`,
`ft/rust/rustaceanvim`, `ft/python/dap-python`.

### Constraints of this module

- Startup cost: without a `.nvim.lua`, only a few `stat`s. Nothing of the core or the trackers
  goes into init.lua; they are store paths in `nixInfo.info.workspace` read with `loadfile`.
  Keep it that way.
- Keymaps go through `wk.add`; user commands/autocmds use the `workspace` augroup.
- The startup load stays at order 50100 (after the lze flush at 50000).

## Verify

- `just checkhealth workspace`: state + self-test of every tracker (which-key checks are
  skipped headless).
- `nix build .#neovim` (after `git add -A`) for nix changes; `just render` to inspect the
  inlined `init.lua` / `_startup.lua`.
- Don't launch an interactive nvim from an agent shell; the user tests a `.nvim.lua` with
  `nvim_dev` in `test/`.
