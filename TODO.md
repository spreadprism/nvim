# TODO

Port of the old config's `lua/plugins/core/editing/` (`~/workspace/nvim`). Done: `blink.lua`
(blink.cmp, blink.indent, blink.pairs → `modules/plugins/core/editing/blink/`), `snippets.lua`
(luasnip → `modules/plugins/core/editing/luasnip/`), `formatting.lua` (conform →
`modules/plugins/core/editing/conform/`), `linting.lua` (nvim-lint →
`modules/plugins/diagnostics/lint/`), mini.ai, mini.move and mini.surround (→
`modules/plugins/core/editing/mini/`), osc52, grug-far, undotree, treesj, puppeteer, submode (+ smart-splits),
smart-paste, quicker.

## Plugins left from `core/editing`

- [x] **luasnip** (`snippets.lua`) → `modules/plugins/core/editing/luasnip/` (snippets in
  `./snippets`, file templates in `./templates`), blink's luasnip preset and `<M-s>` choice
  picker.
- [x] **conform** (`formatting.lua`) → `modules/plugins/core/editing/conform/`, formatters
  from nix (`format.formatters.<name>`, like `lsp.servers`); lua: stylua.
- [x] `langs/*.lua` → `modules/plugins/ft/<ft>/`: lsp + formatter + linter + grammars for
  dockerfile (+ compose detection), go, terraform/hcl, helm (+ detection), java, json (+
  schemastore), just, lua, luau, markdown, nix, proto, python, rust, typescript, yaml.
- [ ] `langs/*.lua` leftovers, not lsp / formatter / linter: neotest (go, lua), dap (go, rust,
  python), rustaceanvim (`<localleader>c` open Cargo.toml), venv-selector + dap-python,
  render-markdown, yaml-companion + helm-ls.nvim, nvim-jdtls (java-debug bundle). commit-lsp:
  not wanted.
- [x] **nvim-lint** (`linting.lua`) → `modules/plugins/diagnostics/lint/`, linters from nix
  (`lint.linters.<name>`); none declared yet, so the plugin isn't installed.
- [ ] The `ast_grep` LSP of `linting.lua` → `lsp.servers.ast_grep` (with its rules dir).
- [x] **mini.ai** (`mini.lua`) → `modules/plugins/core/editing/mini/ai/`, with
  nvim-treesitter-textobjects' queries (no nvim-treesitter).
- [x] Treesitter (`core/treesitter.lua`) → `modules/plugins/core/treesitter/` (grammars from
  nix: `treesitter.grammars`, like `lsp.servers`), context, endwise, textobjects keymaps;
  python's string prefix highlight → `ft/python/init.lua`.
- [x] **mini.move** (`mini.lua`) → `modules/plugins/core/editing/mini/move/`.
- [x] **mini.surround** (`surround.lua`) → `modules/plugins/core/editing/mini/surround/`.
- [x] **treesj** (`editing.lua`) → `modules/plugins/core/editing/treesj/`.
- [ ] **live-command** (`editing.lua`, `multiedit.lua`, same spec twice): DeferredUIEnter,
  `Norm` command + `cnoreabbrev norm Norm`, `<M-e>` in visual mode (multiedit.lua's
  version feeds `: Norm `).
- [x] **puppeteer** (`editing.lua`) → `modules/plugins/core/editing/puppeteer/` (lazy on its
  filetypes).
- [x] **submode** (`editing.lua`): only used by `core/ui/splits.lua` (smart-splits' `<C-w>r`
  resize mode) → `modules/plugins/core/ui/splits/`, ported with smart-splits.
- [x] **osc52** (`clipboard.lua`) → `modules/plugins/core/editing/osc52/`: neovim's own OSC 52
  provider, no plugin.
- [x] **smart-paste** (`clipboard.lua`) → `modules/plugins/core/editing/smart-paste/` (without
  its `]p` / `[p`: taken by the treesitter parameter moves).
- [x] **quicker** (`quickfix.lua`) → `modules/plugins/core/editing/quicker/`.
- [x] **grug-far** (`search-replace.lua`) → `modules/plugins/core/editing/grug-far/`.
- [x] **undotree** (`undo.lua`) → `modules/plugins/core/editing/undotree/`: neovim's own
  (`nvim.undotree`), no plugin.

## `lsp.lua` leftovers

- [ ] Inlay hints on `LspAttach` when supported, only while not in insert mode.
- [ ] LSP keymaps on attach: `gd` `gt` `gr` `gi` (snacks pickers in the old config: needs a
  picker), `<F2>` rename, and the rest of the file.

## blink leftovers

- [ ] Sources: `blink-cmp-git` and `blink-cmp-conventional-commits` (gitcommit), with pins.
- [ ] Not ported, plugins this config doesn't have: crust (ghost text, `<M-l>`, its
  `<M-a>` / `<M-j>` / `<M-k>` / `<M-x>` branches, `BlinkCmpMenuOpen` hook, completion
  source), dbab (sql source), blink-compat (no nvim-cmp source in use).
