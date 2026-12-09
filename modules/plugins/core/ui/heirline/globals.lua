-- Shared table the other files fill and ./init.lua hands to heirline:
--   heirline.components.<name> = { ... }   reusable pieces (./<bar>/components/*.lua, inlined first)
--   heirline.bars.<bar> = { ... }          a whole bar, built from the components (./<bar>/init.lua)
-- heirline is lazy (UIEnter), so these files must not `require("heirline...")` at the
-- top level, only inside functions (`condition`, `provider`, `init`, ...).
--
-- How a component stays cheap (heirline evaluates the whole bar on every statusline redraw):
-- its file computes the value in an autocmd, keeps it in a local, and calls `heirline.redraw()`;
-- `provider` / `condition` only read that local. No component uses heirline's `update` field
-- (its per window cache). Colors are names (`fg = "blue"`), defined in ./init.lua.
---@module 'heirline'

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
_G.heirline = {
	bars = {},
	components = {},
	redraw = vim.schedule_wrap(function()
		pcall(vim.cmd.redrawstatus)
	end),
}
