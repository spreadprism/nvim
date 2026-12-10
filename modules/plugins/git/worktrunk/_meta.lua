---@meta
---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field
-- (this file is also loaded as its own store copy, a lazydev library: every definition twice)
-- LuaLS types of the `worktrunk` global (./init.lua) and of the `wt list --format json` rows
-- (schema 2, `wt list --help`), a lazydev library triggered by the word `worktrunk`
-- (./default.nix). Never run. A field is absent when there is nothing to report.

---@class Worktrunk.Diff
---@field added integer
---@field deleted integer

---@class Worktrunk.Head
---@field sha string
---@field short_sha string
---@field subject string first line of the commit message
---@field committed_at string RFC 3339

---@class Worktrunk.Changes
---@field staged boolean
---@field modified boolean
---@field untracked boolean
---@field renamed boolean
---@field deleted boolean
---@field conflicted boolean
---@field diff Worktrunk.Diff against HEAD

---@class Worktrunk.WorktreeInfo
---@field path string
---@field main boolean the primary (base) worktree
---@field current boolean the worktree nvim is in (`wt` runs from nvim's cwd)
---@field previous boolean the previous worktree of `wt switch`
---@field detached boolean
---@field changes Worktrunk.Changes

---@class Worktrunk.DefaultBranch
---@field ahead integer
---@field behind integer
---@field diff Worktrunk.Diff since the merge base

---@class Worktrunk.Pr
---@field number integer
---@field url string

--- One row of `wt list`: a worktree, a local branch or a remote branch.
---@class Worktrunk.Worktree
---@field branch? string nil for a detached HEAD
---@field remote? string remote-only branch rows
---@field head? Worktrunk.Head nil for an unborn branch
---@field worktree? Worktrunk.WorktreeInfo absent on branch-only rows
---@field default_branch? Worktrunk.DefaultBranch absent on the default branch itself
---@field pr? Worktrunk.Pr with `full`

---@class Worktrunk.List
---@field schema 2
---@field repo { default_branch: string }
---@field items Worktrunk.Worktree[]

---@class Worktrunk.Query
---@field cwd? string directory `wt` runs from (default: nvim's cwd)
---@field branches? boolean include branches without a worktree
---@field remotes? boolean include remote branches
---@field full? boolean forge data (PR numbers, CI): slow

--- `wt merge` flags, one field each (`--no-remove`, `--stage all`, ...).
---@class Worktrunk.MergeOpts
---@field target? string target branch; picked when nil
---@field no_squash? boolean
---@field no_commit? boolean
---@field no_rebase? boolean
---@field no_remove? boolean keep the merged worktree
---@field no_ff? boolean
---@field stage? "all"|"tracked"|"none"
---@field no_hooks? boolean

--- snacks picker options, plus:
---@class Worktrunk.PickerOpts: snacks.picker.Config
---@field branches? boolean include branches without a worktree (default true)
---@field remotes? boolean include remote branches (default true)

--- `data` of `User WorktrunkSwitch`, fired after a switch (`:cd` + buffers done).
---@class WorktrunkSwitchEvent
---@field branch? string
---@field path string the worktree nvim moved to
---@field from string the one it came from
---@field action? string what `wt switch` did: "switched", "created", "already_at", ...
---@field created boolean the worktree was created by this switch

---@class Worktrunk
---@field list fun(q?: Worktrunk.Query): Worktrunk.Worktree[] rows with a worktree (cached)
---@field base fun(q?: Worktrunk.Query): Worktrunk.Worktree? the primary worktree
---@field current fun(q?: Worktrunk.Query): Worktrunk.Worktree? the worktree nvim is in
---@field find fun(name: string): Worktrunk.Worktree? by branch or path
---@field name fun(wt: Worktrunk.Worktree): string its branch, or its path when detached
---@field invalidate fun() drop the cached `wt list`
---@field prefetch fun(q?: Worktrunk.Query) warm the cache in the background
---@field switch fun(name?: string, opts?: { cwd?: string }) the picker without a name
---@field create fun(name?: string, base?: string) asks for what is missing
---@field delete fun(name?: string) the current worktree without a name (never the base)
---@field merge fun(opts?: Worktrunk.MergeOpts) the current worktree into `target`, then follow it
---@field pick fun(opts?: Worktrunk.PickerOpts, on_choice?: fun(wt: Worktrunk.Worktree)) switches without `on_choice`
worktrunk = {}
