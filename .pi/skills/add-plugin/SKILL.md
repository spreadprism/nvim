---
name: add-plugin
description: Add a neovim plugin to this neonix config (nix-wrapper-modules + flake-parts + tack + lze). Use when the user asks to add, install, enable, or lazy-load a neovim plugin, a colorscheme, or a plugin's runtime tool (LSP server, formatter, CLI) in this repo.
---

# Add a plugin

Every plugin is: a tack pin, a feature dir under `modules/plugins/`, a `default.nix`
declaring the spec, and (usually) an `init.lua` inlined into the single generated init.lua.
Read `AGENTS.md` at the repo root first if you have not.

## 1. Pin it (tack, `plugins` group)

Add one line to the `[inputs.plugins]` table of `.tack/pins.toml` (the last table of the
file, so appending at the end works). Don't open a new `[inputs.plugins.<name>]` table:

```toml
[inputs.plugins]
# ...
<name>.url = "gh:<owner>/<repo>"
```

A pin needing more than `url` gets more dotted keys on its own lines (`<name>.dir = "..."`).

Then lock it: `tack update <name>`.

- `<name>` **MUST be the plugin's top-level lua module**, the string you pass to `require`
  (`lua/<name>/` or `lua/<name>.lua` in its repo), not the repo name:
  `nvim-tree/nvim-web-devicons` is `nvim-web-devicons`, `folke/tokyonight.nvim` is `tokyonight`.
  It is also the spec name and the pack dir name neovim sees (`pack/*/start/<name>`), and it
  will be used to generate the `require` for lze (`on_require`) and lazydev.
- Don't guess it: look at the repo's `lua/` dir (or lock the pin under a temporary name, build
  it with the command in "Verify" and `ls <out>/lua`). With several top-level modules, use the
  one its `setup` lives in.
- Do **not** use `tack add plugins.<name> ...`: it writes a quoted `"plugins.<name>"` key
  outside the group, so it is never built as a plugin. If it happened: `tack undo`.
- The pin becomes `config.nvim-lib.neovimPlugins.<name>` automatically.

## 2. Feature dir

Pick a place under `modules/plugins/` (`core/` for always-on basics, otherwise a
fitting category dir, e.g. `modules/plugins/ui/<name>/`). One feature per dir.

### `default.nix`

Starts with a comment saying what it does and its init.lua order.

Start plugin (loaded at startup):

```nix
# <name>: <what it does>, configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.<name>.data = config.nvim-lib.neovimPlugins.<name>;
    initLua.modules.${config.nvim-lib.moduleName ./.}.order = 1000;
  };
}
```

Lazy plugin (loaded by lze on an event / cmd / key / ft):

```nix
{
  flake.wrappers.neovim = {config, ...}: {
    specs.<name> = {
      data = config.nvim-lib.neovimPlugins.<name>;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
```

Extras on the spec when needed:

- `runtimePkgs = with pkgs; [ ripgrep ];`: on PATH only while the spec is enabled
  (take `pkgs` in the module args).
- Plugin dependencies: make `specs.<name>` a list, like `modules/neovim/lze/default.nix`:
  `specs.<name> = with config.nvim-lib.neovimPlugins; [ <name> { name = "dep"; data = dep; } ];`
  (each dep also needs its own pin).

- Language server (no plugin needed): in the language's `ft/<ft>/default.nix`,
  `lsp.servers.<name> = { package = pkgs.<server>; config = { ... }; };` with `<name>` from
  nvim-lspconfig's `lsp/` dir (see `modules/plugins/diagnostics/lsp/default.nix`).
- Formatter (no plugin needed): in the language's `ft/<ft>/default.nix`,
  `format.formatters.<name> = { package = pkgs.<tool>; filetypes = [ "<ft>" ]; };` with
  `<name>` from conform's `lua/conform/formatters/` dir (optional `priority`, `config`; see
  `modules/plugins/core/editing/conform/default.nix`).
- Linter (no plugin needed): in the language's `ft/<ft>/default.nix`,
  `lint.linters.<name> = { package = pkgs.<tool>; filetypes = [ "<ft>" ]; };` with `<name>`
  from nvim-lint's `lua/lint/linters/` dir (optional `priority`, `config`; see
  `modules/plugins/diagnostics/lint/default.nix`).
- Treesitter grammar (no plugin needed): in the language's `ft/<ft>/default.nix`,
  `treesitter.grammars = [ "<lang>" ];` (nvim-treesitter names; see
  `modules/plugins/core/treesitter/default.nix`).
- Debug adapter (no plugin needed): in the language's `ft/<ft>/default.nix`,
  `dap.adapters.<name> = { config = ...; packages = [ pkgs.<debugger> ]; };` (see
  `modules/plugins/debugging/dap/default.nix`, `ft/go` for a function adapter).
- Test adapter: in the language's `ft/<ft>/default.nix`, pin it (named after its lua module)
  and `neotest.adapters.<name> = { config = { ... }; };` (see
  `modules/plugins/testing/neotest/default.nix`).
- Never `pkgs.vimPlugins.<x>`: every plugin is a tack pin. One with a native part (rust / C lib,
  helper binary) gets a build step in its `default.nix` from the same pin, with
  `pkgs.rustPlatform.buildRustPackage { src = <the pin>; cargoLock.lockFile = "${src}/Cargo.lock"; }`
  then either `runtimePkgs` (a binary on PATH) or
  `data = src.overrideAttrs (old: { preInstall = ...; })` to link the lib into the plugin
  (`core/editing/blink/cmp`).
- lazydev: the plugin is a LuaLS library triggered by `require("<name>")` automatically. If it
  sets a global (like `wk`, `lze`), add `lazydev.words = [ "<global>" ];` on the spec (a spec
  with `data` becomes `specs.<name> = { data = ...; lazydev.words = [ ... ]; };`).
- Colorscheme highlights: nothing to do. The scheme's groups / integration for the plugin
  are enabled automatically from the pin's repo name (plugins/core/ui/colorscheme).

Optional / conditional features: wrap everything in `config = lib.mkIf <cond> { ... };`.
When off, define **nothing**. Never write `enable = false` on the spec or on
`initLua.modules`; not declaring the init.lua is what leaves it out.

### `init.lua`

Plain lua, tabs. It is inlined into init.lua inside `do ... end` (never a top-level `return`:
it would end all of init.lua; guard with `if cond then ... end`), so locals stay local;
do not `return` a module and do not `require` anything from the config.

Start plugin:

```lua
require("<module>").setup({
	-- options
})
```

Lazy plugin (`lze` and `nixInfo` are globals by now):
`for_cat` and `on_require` default to the spec name, don't write them. The spec is therefore
always lazy (loaded at least on `require("<name>")`); `lazy = false` loads it right away.

```lua
lze.load({
	"<name>",
	cmd = "<Cmd>", -- or event = "DeferredUIEnter", ft = "lua", keys = { ... }
	after = function()
		require("<module>").setup({})
	end,
})
```

Keymaps: always through which-key, never `vim.keymap.set` (see AGENTS.md):

```lua
wk.add({
	{ "<leader>f", group = "find" },
	{ "<leader>ff", "<cmd>Foo<cr>", mode = "n", desc = "Find foo" },
})
```

For a lazy plugin, map with `wk.add` to a function that `require`s the plugin (lze's
`on_require` loads it) or to `<cmd>Foo<cr>` of a `cmd` in its spec. lze's `keys` handler is
removed here (see AGENTS.md "Lazy loading").

`lze.load` only queues during startup (one batched registration at the end of init.lua): never
`require` a lazy plugin or call `lze.trigger_load` at the top level of an init.lua, only inside
autocmds, keymaps or hooks.

Only declare `initLua.modules.<dir>` when the `init.lua` exists: a declared key without
an init.lua throws at eval.

### Ordering

`order` is `lib.mkOrder`, lower runs first, default 1000. Taken: init 0, opts 10,
nixInfo 100, lze 200, which-key 210, keymaps 220, colorscheme 250, icons 300; after the modules,
the lze flush 50000 and the workspace file 50100. Plugins normally stay at 1000; go lower only
if something later depends on it at startup.

A plugin that should be configurable per project from a workspace file (`.nvim.lua`) with its
side effects undone on reload gets a tracker: `workspace.trackers.<name> = ./_workspace.lua;`
(AGENTS.md "Workspace", examples in `diagnostics/lsp`, `debugging/dap`).

## Colorscheme variant

Colorschemes live in `modules/plugins/core/colorscheme/<name>/` and the `colorscheme`
enum is built from those dir names, so no edit to the parent is needed:

- `default.nix`: `config = lib.mkIf (config.colorscheme == "<name>") { specs.<name> = { data = ...; lazy = config.compile_colorscheme; }; };`
  (no `initLua.modules`: `../default.nix` compiles the selected scheme to `colors/neonix.lua`
  at build time, or inlines its init.lua at order 250 with `compile_colorscheme = false`)
- `init.lua`: `require("<name>").setup({...})` then `vim.cmd.colorscheme("<name>")`.
  Match the existing schemes' transparency settings unless told otherwise.
- To try it: set `colorscheme = "<name>";` in `nvim_dev.nix`, not in the shipped default.

## 3. Verify (never launch nvim from the agent shell)

```sh
git add -A   # flakes only see tracked files
nix eval .#packages.x86_64-linux.neovim.configuration.settings.cats      # spec present + true
nix eval --json .#packages.x86_64-linux.neovim.configuration.initLua.modules --apply builtins.attrNames
nix build --no-link .#neovim     # or .#neovim-dev when the change is only active via nvim_dev.nix
```

- `just render` (just tool) prints the generated init.lua: check the `-- [[ modules/.../init.lua ]]`
  header appears once and in the expected place.
- Check setup option names against the pinned source rather than memory. Build the plugin with
  `nix build --impure --no-link --print-out-paths --expr 'let f = builtins.getFlake (toString ./.); in f.packages.x86_64-linux.neovim.configuration.nvim-lib.neovimPlugins.<name>'`
  and grep its `lua/` dir for the config keys.
- For conditional features, also eval the off state:
  `(...neovim.configuration.extendModules { modules = [{ <option> = ...; }]; }).config.settings.cats`
  and confirm the spec and init.lua are both gone.
- Tell the user to try it with `nvim_dev`.

## Checklist

- [ ] `<name>.url` under `[inputs.plugins]` in `.tack/pins.toml`, `<name>` = the `require` name, locked with `tack update <name>`
- [ ] `modules/plugins/<category>/<name>/default.nix` with a header comment
- [ ] `init.lua` (tabs), declared via `initLua.modules.${moduleName ./.}` (unless colorscheme)
- [ ] lazy: `lazy = true` in nix + `lze.load` (no `for_cat` / `on_require`: both default to the name)
- [ ] no `enable = false` anywhere; off means not defined
- [ ] every keymap through `wk.add` with a `desc` (no `vim.keymap.set`)
- [ ] `git add -A`, `nix eval` cats + modules, `nix build`
- [ ] update `AGENTS.md` layout if a new category dir or order slot was added
