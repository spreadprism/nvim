## Extending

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
