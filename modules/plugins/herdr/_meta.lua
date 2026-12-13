---@meta
---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field
-- (this file is also loaded as its own store copy, a lazydev library: every definition twice)
-- LuaLS types of the `herdr` global (./init.lua), a lazydev library triggered by the word
-- `herdr` (./default.nix). Never run.

---@alias Herdr.Direction "left"|"down"|"up"|"right"

---@class Herdr
---@field session string herdr session (`HERDR_SESSION`, else the name in the socket path, else `default`)
---@field workspace string? its workspace (`HERDR_WORKSPACE_ID`, else the prefix of the tab / pane id: `w1S`)
---@field tab string? its tab (`HERDR_TAB_ID`, e.g. `w1S:t1`)
---@field pane string this neovim's pane (`HERDR_PANE_ID`, e.g. `w1S:p1`)
---@field socket string herdr's API socket
---@field marker string the file that tells herdr's <C-arrows> this pane runs neovim
---@field request fun(method: string, params?: table, cb?: fun(err: string?, result: table?)) herdr's socket API (`herdr api schema --json`); `cb` on the main loop, errors notified without it
---@field navigate fun(dir: Herdr.Direction) the window in `dir`, else herdr's pane there

--- Only inside a herdr pane.
---@type Herdr?
herdr = nil
