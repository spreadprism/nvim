---@meta
---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field
-- (this file is also loaded as its own store copy, a lazydev library: every definition twice)
-- LuaLS types of the `heirline` global (./globals.lua), a lazydev library triggered by the
-- word `heirline` (./default.nix). Never run. `StatusLine` comes from heirline itself (same
-- trigger).

-- a heirline component, plus the state our bars keep on `self` (a child reads its parents' fields)
---@class Bar: StatusLine
---@field bufnr? integer buffer of the window being drawn, set by the bar's `init`
---@field win? integer window being drawn (winbar)
---@field mode_color? fun(): string color name of the current mode (statusline)
---@field [string] any per component state, set in its `init`

---@class Heirline
---@field bars { statusline?: Bar, winbar?: Bar, statuscolumn?: Bar, tabline?: Bar }
---@field components table<string, Bar>
---@field redraw fun() redraw the statusline (scheduled): for components fed by an autocmd
---@field lsp? HeirlineLsp how the LSP component shows each server (./statusline/components/lsp.lua)
---@field diffview? { file: fun(win: integer): string? } real path of a diffview diff window's file (./winbar/components/diffview.lua)
heirline = {}
