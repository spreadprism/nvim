-- Shared table the other files fill and ./init.lua hands to heirline:
--   heirline.components.<name> = { ... }   reusable pieces (./<bar>/components/*.lua, inlined first)
--   heirline.bars.<bar> = { ... }          a whole bar, built from the components (./<bar>/init.lua)
-- heirline is lazy (UIEnter), so these files must not `require("heirline...")` at the
-- top level, only inside functions (`condition`, `provider`, `init`, ...).
---@module 'heirline'

-- a heirline component, plus the state our bars keep on `self`
---@class Bar: StatusLine
---@field bufnr? integer buffer of the window being drawn, set by the bar's `init`

---@class Heirline
---@field bars { statusline?: Bar, winbar?: Bar, statuscolumn?: Bar, tabline?: Bar }
---@field components table<string, Bar>
_G.heirline = { bars = {}, components = {} }
