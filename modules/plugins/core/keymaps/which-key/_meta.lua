---@meta
---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field
-- (this file is also loaded as its own store copy, a lazydev library: every definition twice)
-- LuaLS type of the `wk` global (./init.lua), a lazydev library triggered by the word `wk`
-- (./default.nix). Never run. `wk.*` types come from which-key itself (same trigger).

-- which-key's API, with `add` queued until which-key is set up
---@class Wk: wk
---@field add fun(mappings: wk.Spec, opts?: wk.Parse) store the spec until which-key is set up, then add it
---@field on_load fun(fn: fun()) run `fn` once which-key is set up, in order with the queued `add`s
wk = {}
