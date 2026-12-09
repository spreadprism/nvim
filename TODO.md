# TODO

Port of the old config's `lua/plugins/core/editing/` (`~/workspace/nvim`). Done: `blink.lua`
(blink.cmp, blink.indent, blink.pairs → `modules/plugins/core/editing/blink/`), `snippets.lua`
(luasnip → `modules/plugins/core/editing/luasnip/`), `formatting.lua` (conform →
`modules/plugins/core/editing/conform/`), `linting.lua` (nvim-lint →
`modules/plugins/diagnostics/lint/`), mini.ai, mini.move and mini.surround (→
`modules/plugins/core/editing/mini/`), osc52, grug-far, undotree, treesj, puppeteer, submode (+ smart-splits),
smart-paste, quicker.

## Plugins left from `core/editing`

- [x] **neotest** (`testing/neotest.lua`) → `modules/plugins/testing/neotest/`, adapters from
  nix (`neotest.adapters.<name>`, like `lsp.servers`): go (neotest-golang), lua (neotest-plenary).
- [x] **rustaceanvim** (`langs/rust.lua`) → `modules/plugins/ft/rust/rustaceanvim/`, with its
  neotest adapter and `<localleader>c` (open Cargo.toml).
- [x] **dap** (`dap.lua`) → `modules/plugins/debugging/` (dap, dapui, virtual-text), adapters
  from nix (`dap.adapters.<name>`): go (delve); rust through rustaceanvim (codelldb).
- [x] **overseer** (`overseer.lua`) → `modules/plugins/core/overseer/`; neotest consumer and
  `<leader>dt` (debug nearest test) in `testing/neotest`; statusline components for both.
- [ ] dap leftovers: python (dap-python + venv-selector), the per-workspace debug
  configurations (`internal/workspace`, `.nvim.lua`).
- [ ] `langs/*.lua` leftovers, not lsp / formatter / linter: venv-selector + dap-python,
  render-markdown, yaml-companion + helm-ls.nvim, nvim-jdtls (java-debug bundle). commit-lsp:
  not wanted.

## `lsp.lua` leftovers

- [ ] Inlay hints on `LspAttach` when supported, only while not in insert mode.
- [ ] LSP keymaps on attach: `gd` `gt` `gr` `gi` (snacks pickers in the old config: needs a
  picker), `<F2>` rename, and the rest of the file.

## blink leftovers

- [ ] Sources: `blink-cmp-git` and `blink-cmp-conventional-commits` (gitcommit), with pins.
- [ ] Not ported, plugins this config doesn't have: crust (ghost text, `<M-l>`, its
  `<M-a>` / `<M-j>` / `<M-k>` / `<M-x>` branches, `BlinkCmpMenuOpen` hook, completion
  source), dbab (sql source), blink-compat (no nvim-cmp source in use).
