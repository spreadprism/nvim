# TODO

Port of the old config's `lua/plugins/core/editing/` (`~/workspace/nvim`). Done: `blink.lua`
(blink.cmp, blink.indent, blink.pairs → `modules/plugins/core/editing/blink/`).

## Plugins left from `core/editing`

- [ ] **luasnip** (`snippets.lua`): lazy on DeferredUIEnter, `history`, `update_events =
  InsertLeave`, `LuasnipChoice` highlight (purple, no bg) → `on_highlights`; loads snippets
  from `lua/snippets/` (needs a home in this repo) and `require("templates").setup()`
  (a local module of the old config); choice keymaps `<M-n>` / `<M-p>` / `<M-1>`..`<M-9>`
  (through `wk.add`). Then in blink: `snippets = { preset = "luasnip" }` and the
  `select_choice` step of `<M-s>`.
- [ ] **conform** (`formatting.lua`): DeferredUIEnter, `formatters_by_ft["*"] =
  { "trim_whitespace" }`, format on `BufWritePre`. Formatters per language could come
  from nix like the LSP servers (`ft/<ft>/default.nix`).
- [ ] **nvim-lint** (`linting.lua`): DeferredUIEnter, lint on `BufWritePost` from the project
  root (`lint_root`: LSP root, else `.git` / `.nvim.lua`, else cwd). Same nix question for
  linters. The `ast_grep` LSP of that file → `lsp.servers.ast_grep` (with its rules dir).
- [ ] **mini.ai** (`mini.lua`): UIEnter, treesitter text objects (`a` `f` `l` `i` `c` `r`
  `p`), no next/last mappings. Needs nvim-treesitter textobjects queries.
- [ ] **mini.move** (`mini.lua`): DeferredUIEnter, defaults.
- [ ] **mini.surround** (`surround.lua`): DeferredUIEnter, `sa` / `ds` / `cs`,
  `n_lines = 50`, `search_method = "cover_or_next"`.
- [ ] **treesj** (`editing.lua`): `cmd` TSJSplit / TSJJoin, keys `gs` split, `gj` join, no
  default keymaps.
- [ ] **live-command** (`editing.lua`, `multiedit.lua`, same spec twice): DeferredUIEnter,
  `Norm` command + `cnoreabbrev norm Norm`, `<M-e>` in visual mode (multiedit.lua's
  version feeds `: Norm `).
- [ ] **puppeteer** (`editing.lua`): DeferredUIEnter, defaults.
- [ ] **submode** (`editing.lua`): check what it was used for (no config in the file).
- [ ] **osc52** (`clipboard.lua`): only over SSH (`SSH_CLIENT` / `SSH_TTY`), sets
  `vim.g.clipboard` in `before`. Neovim 0.10+ ships an OSC 52 provider: maybe drop the
  plugin.
- [ ] **smart-paste** (`clipboard.lua`): DeferredUIEnter, defaults.
- [ ] **quicker** (`quickfix.lua`): DeferredUIEnter, `<M-q>` toggle quickfix.
- [ ] **grug-far** (`search-replace.lua`): `cmd` GrugFar, `startInInsertMode = false`;
  `<M-r>` open (in oil / fyler: prefilled with the shown dir), `<M-R>` current file,
  visual `<M-r>` / `<M-R>` with the selection.
- [ ] **undotree** (`undo.lua`): DeferredUIEnter, `position = "right"`, `<M-u>` toggle.

## `lsp.lua` leftovers

- [ ] Inlay hints on `LspAttach` when supported, only while not in insert mode.
- [ ] LSP keymaps on attach: `gd` `gt` `gr` `gi` (snacks pickers in the old config: needs a
  picker), `<F2>` rename, and the rest of the file.

## blink leftovers

- [ ] Sources: `blink-cmp-git` and `blink-cmp-conventional-commits` (gitcommit), with pins.
- [ ] Not ported, plugins this config doesn't have: crust (ghost text, `<M-l>`, its
  `<M-a>` / `<M-j>` / `<M-k>` / `<M-x>` branches, `BlinkCmpMenuOpen` hook, completion
  source), dbab (sql source), blink-compat (no nvim-cmp source in use).
