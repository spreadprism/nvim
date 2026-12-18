---@meta
---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field
-- (this file is also loaded as its own store copy, a lazydev library: every definition twice)
-- The `lint` global of a workspace file (`.nvim.lua`): the linters run on write, by filetype
-- (./_workspace.lua). A LuaLS library for `.nvim.lua` buffers (lazydev), never run.

--- Linters run on write, by filetype (or `"*"`: every filetype, after its own), overriding the
--- config's; undone when the workspace file is unloaded.
---   `false`: no linting on write (for `"*"`: none of the `"*"` linters)
---   a list of nvim-lint linter names: run instead of the config's
---   `nil`: back to the config's
---@type table<string, false|workspace.lint.Linter[]>
lint = {}
