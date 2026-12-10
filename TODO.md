# TODO

Port of the old config's `lua/plugins/core/editing/` (`~/workspace/nvim`). Done: `blink.lua`
(blink.cmp, blink.indent, blink.pairs → `modules/plugins/core/editing/blink/`), `snippets.lua`
(luasnip → `modules/plugins/core/editing/luasnip/`), `formatting.lua` (conform →
`modules/plugins/core/editing/conform/`), `linting.lua` (nvim-lint →
`modules/plugins/diagnostics/lint/`), mini.ai, mini.move and mini.surround (→
`modules/plugins/core/editing/mini/`), osc52, grug-far, undotree, treesj, puppeteer, submode (+ smart-splits),
smart-paste, quicker.

## Plugins left from `core/editing`

- [ ] `langs/*.lua` leftovers, not lsp / formatter / linter: render-markdown, yaml-companion + helm-ls.nvim, nvim-jdtls (java-debug bundle).

## Plugins left from the rest of the old config

- [x] kulala.nvim (`plugins/kulala.lua`) → replaced by gooseman.nvim (kulala went closed-source):
  `modules/plugins/ft/http/gooseman/`. Env files: `http-client.env.json` → `gooseman.json`.
- [x] atlas.nvim (`core/git/atlas.lua`) → `modules/plugins/git/atlas/` (keymaps moved to the new schema).
- [ ] symbols (`core/symbols.lua`, spreadprism/symbols.nvim): `<M-s>` / `<M-S>` pickers.
- [x] neogen (`core/comments.lua`) → `modules/plugins/core/editing/neogen/`.
- [x] visual-whitespace (`core/ui/buffer.lua`) → `modules/plugins/core/ui/visual-whitespace/`.

- [x] dbab (`plugins/database.lua`, fork `new_features`) + `internal/workspace/db` →
  `modules/plugins/database/dbab/`: `db.connection("mysql" | "postgres", {...})` in `.nvim.lua`.

## Internal modules left (`lua/internal/`)

- [ ] workspace switching (`workspace/registry.lua` + `switch.lua`, workspaces.nvim): discover
  `~/workspace/*` projects, picker → `:cd` → ordered `DirChanged` routine. `<leader>ww` now only
  opens the `.nvim.lua`.
- [x] per-workspace shada file (`shada.lua`) → `modules/plugins/core/shada/`.
- [x] diffcount statusline component (`(2/5)` hunk position in diffs) →
  `modules/plugins/core/ui/heirline/statusline/components/diffcount.lua`.
- [ ] statusline components: copilot, crust, wc.
- [ ] neogit helpers (`git.lua`): check against the neogit module.
