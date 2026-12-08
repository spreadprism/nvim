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
- [ ] neotest leftovers: the rust adapter (`rustaceanvim.neotest`: needs rustaceanvim, then
  `neotest.adapters.rust = { plugin = null; module = "rustaceanvim.neotest"; };`), the overseer
  consumer (needs overseer), `<leader>dt` dap test (needs dap).
- [ ] `langs/*.lua` leftovers, not lsp / formatter / linter: dap (go, rust,
  python), rustaceanvim (`<localleader>c` open Cargo.toml), venv-selector + dap-python,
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
