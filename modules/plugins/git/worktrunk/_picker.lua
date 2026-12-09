-- worktrunk (./init.lua): snacks picker over `wt list`, modelled on the `wt switch` one: sigil
-- filters typed as a prefix (`@` current, `^` base, `-` previous, `pr:{N}` / `mr:{N}` PRs), rows
-- for branches without a worktree, multi-select delete, create / refresh. Loaded on first use by
-- ./init.lua (`lib.load("picker")`). Its colors are `on_highlights` (./default.nix).
--   <CR> switch (creates the worktree of a branch without one)
--   <C-d> delete the selected worktrees, <C-n> create a branch named after the input, <C-r> refresh
local lib = ...
local cli = lib.load("cli")

local M = {}

---@class worktrunk.PickerItem: snacks.picker.finder.Item
---@field branch string
---@field path? string
---@field current boolean
---@field main boolean
---@field created boolean the worktree exists on disk
---@field previous boolean the previous worktree (`-`)
---@field remote? string remote-only branch
---@field pr? integer PR / MR number
---@field worktrunk Worktrunk.Worktree the `wt list` row

---@alias worktrunk.PickerKind "current"|"main"|"previous"|"pr"

-- nf-md-circle / nf-md-circle_outline, as byte escapes: tooling strips private-use codepoints
local icons = {
	created = "\243\176\157\165",
	uncreated = "\243\176\157\166",
}

---@param raw Worktrunk.Worktree
---@return string
local function gutter(raw)
	local info = raw.worktree
	return info and info.current and "@" or info and info.main and "^" or " "
end

---@param raw Worktrunk.Worktree
---@return worktrunk.PickerItem
local function to_item(raw)
	local branch = raw.branch or "?"
	local path = raw.worktree and raw.worktree.path
	return {
		text = branch .. " " .. (raw.head and raw.head.subject or ""),
		branch = branch,
		path = path,
		file = path,
		dir = path ~= nil,
		current = raw.worktree and raw.worktree.current or false,
		main = raw.worktree and raw.worktree.main or false,
		created = path ~= nil,
		previous = raw.worktree and raw.worktree.previous or false,
		remote = raw.remote,
		pr = raw.pr and raw.pr.number or nil,
		worktrunk = raw,
	}
end

--- current worktree, base, other worktrees, local branches, remote branches
---@param item worktrunk.PickerItem
---@return integer
local function rank(item)
	if item.current then
		return 0
	elseif item.created then
		return item.main and 1 or 2
	end
	return item.remote and 4 or 3
end

--- Uncommitted changes of a worktree, else the diff against the default branch.
---@param raw Worktrunk.Worktree
---@return integer added, integer deleted
local function diffstat(raw)
	local d = (raw.worktree and raw.worktree.changes and raw.worktree.changes.diff)
		or (raw.default_branch and raw.default_branch.diff)
	return d and d.added or 0, d and d.deleted or 0
end

--- The sigil prefix of the pattern; the rest keeps fuzzy matching.
---@param pattern string
---@return worktrunk.PickerKind? kind, integer? number, string rest
function M.parse_pattern(pattern)
	local number, rest = pattern:match("^[pm]r:(%d*)%s*(.*)$")
	if number then
		return "pr", tonumber(number), rest
	end
	rest = pattern:match("^[pm]r%s+(.*)$") or (pattern:match("^[pm]r$") and "")
	if rest then
		return "pr", nil, rest
	end
	local sigil
	sigil, rest = pattern:match("^([@%^%-])%s*(.*)$")
	local kinds = { ["@"] = "current", ["^"] = "main", ["-"] = "previous" }
	if sigil then
		return kinds[sigil], nil, rest
	end
	return nil, nil, pattern
end

---@param item worktrunk.PickerItem
---@param kind? worktrunk.PickerKind
---@param number? integer
---@return boolean
local function matches_kind(item, kind, number)
	if kind == "pr" then
		return item.pr ~= nil and (number == nil or item.pr == number)
	end
	return kind == nil or item[kind] == true
end

--- Filter hook: takes the sigil off the pattern (into `filter.meta`); `true` re-runs the finder
--- when it changed, so the rows follow it (cheap: `wt list` is cached).
---@param picker snacks.Picker
---@param filter snacks.picker.Filter
---@return boolean
local function transform(picker, filter)
	local state = picker.opts.wt_state
	local kind, number, rest = M.parse_pattern(filter.pattern)
	filter.pattern = rest
	filter.meta.wt_kind, filter.meta.wt_number = kind, number
	local changed = state.kind ~= kind
	state.kind = kind
	return changed
end

--- Synchronous: the rows come from the cache (snacks aborts an async finder on every re-find,
--- dropping late results). A stale entry renders at once; the picker repaints when the
--- background refresh brings different rows. PR numbers need `--full` (forge lookups): only
--- fetched once a `pr:` / `mr:` sigil is typed.
---@param opts snacks.picker.Config
---@param ctx snacks.picker.finder.ctx
---@return worktrunk.PickerItem[]
local function finder(opts, ctx)
	local kind, number = ctx.filter.meta.wt_kind, ctx.filter.meta.wt_number
	local envelope, err
	envelope, err = cli.get({
		branches = opts.branches ~= false,
		remotes = opts.remotes ~= false,
		full = kind == "pr",
	}, function(fresh)
		if not ctx.picker.closed and not (envelope and vim.deep_equal(fresh.items, envelope.items)) then
			ctx.picker:refresh()
		end
	end)
	if not envelope then
		lib.notify(err or "could not list worktrees", vim.log.levels.ERROR)
		return {}
	end

	local entries = {} ---@type worktrunk.PickerItem[]
	for _, raw in ipairs(envelope.items) do
		local entry = to_item(raw)
		if matches_kind(entry, kind, number) then
			entry.idx = #entries + 1
			entries[#entries + 1] = entry
		end
	end
	-- stable: `wt list` order inside each group
	table.sort(entries, function(a, b)
		local ra, rb = rank(a), rank(b)
		if ra ~= rb then
			return ra < rb
		end
		return a.idx < b.idx
	end)
	for i, entry in ipairs(entries) do
		if entry.current then
			ctx.picker.list:set_target(i)
			break
		end
	end
	return entries
end

--- gutter sigil, worktree / branch icon, branch, diffstat, commit
---@param item worktrunk.PickerItem
---@return snacks.picker.Highlight[]
local function format(item)
	local a = require("snacks").picker.util.align
	local raw = item.worktrunk
	local added, deleted = diffstat(raw)
	return {
		{ a(gutter(raw), 2), item.current and "SnacksPickerGitBranchCurrent" or "SnacksPickerComment" },
		{
			a(item.created and icons.created or icons.uncreated, 2),
			-- the same orange as the `@` gutter
			item.created and "SnacksPickerGitBranchCurrent" or "WorktrunkUncreated",
		},
		{ " " },
		{ a(item.branch, 40, { truncate = true }), "SnacksPickerGitBranch" },
		{ " " },
		{ a(added > 0 and ("+%d"):format(added) or "", 7), "WorktrunkAdded" },
		{ a(deleted > 0 and ("-%d"):format(deleted) or "", 7), "WorktrunkDeleted" },
		{ a(raw.head and raw.head.short_sha or "", 8), "SnacksPickerGitCommit" },
	}
end

---@type table<string, snacks.picker.Action.spec>
local actions = {
	worktrunk_switch = function(picker, item)
		picker:close()
		if not item then
			return
		end
		if not item.created then
			lib.notify("creating worktree " .. item.branch, vim.log.levels.INFO)
		end
		lib.load("actions").switch(item.branch)
	end,

	-- every selected worktree (or the one under the cursor), one confirmation for the batch
	worktrunk_delete = function(picker)
		local branches = {}
		for _, item in ipairs(picker:selected({ fallback = true })) do
			if item.created and not item.main then
				branches[#branches + 1] = item.branch
			end
		end
		if #branches == 0 then
			return
		end
		local prompt = #branches == 1 and ("Delete worktree %q?"):format(branches[1])
			or ("Delete %d worktrees? (%s)"):format(#branches, table.concat(branches, ", "))
		require("snacks").picker.util.confirm(prompt, function()
			for _, branch in ipairs(branches) do
				lib.load("actions").delete(branch)
			end
			if not picker.closed then
				cli.invalidate()
				picker:refresh()
			end
		end)
	end,

	-- a *new* branch named after the typed text (`Alt-c` of `wt switch`); the input when empty
	worktrunk_create = function(picker)
		local _, _, rest = M.parse_pattern(vim.trim(picker.input.filter.pattern))
		local branch = vim.trim(rest)
		picker:close()
		lib.load("actions").create(branch ~= "" and branch or nil)
	end,

	-- pick up worktrees created elsewhere
	worktrunk_refresh = function(picker)
		cli.invalidate()
		picker:refresh()
	end,
}

--- Open the picker. `on_choice` replaces the switch.
---@param opts? Worktrunk.PickerOpts
---@param on_choice? fun(wt: Worktrunk.Worktree)
function M.pick(opts, on_choice)
	local keys = {
		["<C-d>"] = "worktrunk_delete",
		["<C-n>"] = "worktrunk_create",
		["<C-r>"] = "worktrunk_refresh",
	}
	local input_keys = vim.tbl_map(function(action)
		return { action, mode = { "n", "i" } }
	end, keys)

	---@type snacks.picker.Config
	local config = {
		source = "worktrunk",
		title = "Worktrees",
		branches = true,
		remotes = true,
		wt_state = {},
		filter = { transform = transform },
		finder = finder,
		format = format,
		preview = "none",
		live = false,
		sort = { fields = { "score:desc", "idx" } },
		layout = {
			preset = "select",
			-- width / height: fractions of the editor; min_* / max_*: columns / lines
			layout = { width = 0.8, min_width = 100, max_width = 160, height = 0.7, min_height = 20, max_height = 40 },
		},
		confirm = "worktrunk_switch",
		actions = actions,
		win = { input = { keys = input_keys }, list = { keys = keys } },
	}
	if on_choice then
		config.confirm = function(picker, item)
			picker:close()
			if item then
				on_choice(item.worktrunk)
			end
		end
	end
	return require("snacks").picker.pick(vim.tbl_deep_extend("force", config, opts or {}))
end

return M
