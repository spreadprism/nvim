---@meta
---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field
-- (this file is also loaded as its own store copy, a lazydev library: every definition twice)
-- The `fmt` global of a workspace file (`.nvim.lua`): the formatters run on save, by filetype
-- (./_workspace.lua). A LuaLS library for `.nvim.lua` buffers (lazydev), never run.

--- Formatters run on save, by filetype (or `"*"`: every filetype, after its own), overriding
--- the config's; undone when the workspace file is unloaded.
---   `false`: no formatting on save (for `"*"`: no trim_whitespace)
---   a list of conform formatter names: run instead of the config's (no LSP formatting)
---   `{}`: no own formatter, the LSP's (if a client can format), then the `"*"` ones
---   `nil`: back to the config's
---@type table<string, false|workspace.format.Formatter[]>
fmt = {}
