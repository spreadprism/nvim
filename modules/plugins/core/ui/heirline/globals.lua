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
-- Types (`Heirline`, `Bar`): ./_meta.lua.
---@type Heirline
_G.heirline = {
	bars = {},
	components = {},
	redraw = vim.schedule_wrap(function()
		pcall(vim.cmd.redrawstatus)
	end),
}
