# TODO

Port of the old config's `lua/plugins/core/editing/` (`~/workspace/nvim`). Done: `blink.lua`
(blink.cmp, blink.indent, blink.pairs → `modules/plugins/core/editing/blink/`), `snippets.lua`
(luasnip → `modules/plugins/core/editing/luasnip/`), `formatting.lua` (conform →
`modules/plugins/core/editing/conform/`), `linting.lua` (nvim-lint →
`modules/plugins/diagnostics/lint/`), mini.ai, mini.move and mini.surround (→
`modules/plugins/core/editing/mini/`), osc52, grug-far, undotree, treesj, puppeteer, submode (+ smart-splits),
smart-paste, quicker.

## Plugins left from `core/editing`

- [x] workspace (`internal/workspace`, exrc.nvim) → `modules/plugins/core/workspace/`: the nearest
  `.nvim.lua`, with `lsp.config` / `dap.config` and everything it does undone on reload
  (design in its `PLAN.md`). Debug configurations are the workspace's: `dap.config("go" |
  "python" | "rust", ...)`.
- [ ] workspace leftovers: try it in `nvim_dev` (trust prompt, `:cd`, LSP restart, `<F5>`,
  `:checkhealth workspace` for the which-key checks); rewrite the old-API files
  (`~/workspace/AOC_2026/.nvim.lua`, `~/workspace/nvim` + its `test/*`); not ported: direnv /
  devenv re-export, buffer migration, overseer disposal on `:cd`, workspace picker, `db`.
- [ ] `langs/*.lua` leftovers, not lsp / formatter / linter: render-markdown, yaml-companion + helm-ls.nvim, nvim-jdtls (java-debug bundle).
