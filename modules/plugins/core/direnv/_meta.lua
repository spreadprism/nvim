---@meta
---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field
-- (this file is also loaded as its own store copy, a lazydev library: every definition twice)
-- LuaLS type of the `direnv` global (./init.lua), a lazydev library triggered by the word
-- `direnv` (./default.nix). Never run.

---@alias DirenvState
---| "none" no `.envrc` from the cwd upward (or direnv is not installed)
---| "running" being evaluated
---| "loaded" its env is applied
---| "failed" it exited with an error (`direnv.error`)
---| "blocked" not allowed: never allowed, changed outside nvim, or denied

---@class Direnv
---@field state DirenvState `User DirenvState` is fired when it (or the file, or the env) changes
---@field file? string the `.envrc` direnv found from the cwd
---@field error? string what direnv printed when the `.envrc` failed
---@field reload fun(force?: boolean) apply the cwd's env (`force`: re-evaluate it even if unchanged)
direnv = {}
