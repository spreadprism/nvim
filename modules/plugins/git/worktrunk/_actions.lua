-- worktrunk (./init.lua): switch / create / delete / merge. Loaded on first use by ./init.lua
-- (`lib.load("actions")`).
--
-- `wt` changes directory through shell integration nvim doesn't have: every switch runs with
-- `--no-cd --format json` and nvim `:cd`s to the path it returns. That global `:cd` fires
-- DirChanged, which reloads the workspace file (plugins/core/workspace), the direnv env
-- (plugins/core/direnv) and the statusline's branch; ./_buffers.lua then moves the buffer list,
-- and `User WorktrunkSwitch` is fired last, with the final state.
local lib = ...
local cli = lib.load("cli")

local M = {}

---@param msg string
---@param level? integer
local function notify(msg, level)
	lib.notify(msg, level or vim.log.levels.INFO)
end

---@param msg string
local function err(msg)
	notify(msg, vim.log.levels.ERROR)
end

--- The worktree layout changed: drop the cache and re-warm the picker's query.
local function refetch()
	cli.invalidate()
	cli.prefetch({ branches = true, remotes = true })
end

--- `wt switch --no-cd`, then follow it: `:cd`, buffers, `User WorktrunkSwitch`.
--- `cwd` runs `wt` from another directory: after a merge nvim's cwd can be a deleted worktree.
---@param opts { branch: string, base?: string, create?: boolean, cwd?: string }
---@return { action?: string, branch?: string, path: string }?
local function run_switch(opts)
	local current = cli.current({ cwd = opts.cwd })
	local from = current and current.worktree.path or vim.fn.getcwd()

	local args = { "switch", "--no-cd", "--yes", "--format", "json" }
	if opts.create then
		args[#args + 1] = "--create"
	end
	if opts.base then
		vim.list_extend(args, { "--base", opts.base })
	end
	args[#args + 1] = opts.branch

	local out = cli.run(args, opts.cwd) --[[@as vim.SystemCompleted]]
	if out.code ~= 0 then
		err(cli.output(out))
		return nil
	end
	local result = cli.decode(out)
	if not result or not result.path then
		err("could not parse the switch result for " .. opts.branch)
		return nil
	end

	vim.cmd.cd(vim.fn.fnameescape(result.path))
	-- after the cd: the warmed entry is keyed on the new cwd
	refetch()
	lib.load("buffers").migrate(from, result.path)

	vim.api.nvim_exec_autocmds("User", {
		pattern = "WorktrunkSwitch",
		modeline = false,
		---@type WorktrunkSwitchEvent
		data = {
			branch = result.branch,
			path = result.path,
			from = from,
			action = result.action,
			created = opts.create == true,
		},
	})
	return result
end

--- Switch to a worktree (created on demand for a branch without one); the picker without one.
---@param name? string branch or worktree path
---@param opts? { cwd?: string }
function M.switch(name, opts)
	if not name then
		return lib.load("picker").pick(nil, function(wt)
			M.switch(cli.name(wt))
		end)
	end
	local result = run_switch({ branch = name, cwd = opts and opts.cwd })
	if result then
		notify("switched to " .. (result.branch or result.path))
	end
end

--- Create a branch and its worktree, then switch to it. Asks for the missing name (input) and
--- base (picker); cancelling either aborts. An existing branch is refused before anything.
---@param name? string
---@param base? string
function M.create(name, base)
	if not name then
		return vim.ui.input({ prompt = "New worktree" }, function(input)
			input = input and vim.trim(input)
			if input and input ~= "" then
				M.create(input, base)
			end
		end)
	end

	local existing = cli.branch(name)
	if existing then
		local where = existing.worktree and (" (" .. existing.worktree.path .. ")") or ""
		return err(("branch %s already exists%s, switch to it instead"):format(name, where))
	end

	if not base then
		return lib.load("picker").pick({ title = "Base for " .. name }, function(wt)
			M.create(name, cli.name(wt))
		end)
	end

	if run_switch({ branch = name, base = base, create = true }) then
		notify("created " .. name)
	end
end

--- Delete a worktree (the current one without `name`), leaving for the base worktree first when
--- nvim is in it. The base worktree is never deleted.
---@param name? string branch or worktree path
function M.delete(name)
	local target = name and cli.find(name) or cli.current()
	if not target then
		return err(name and ("no worktree matching " .. name) or "not inside a worktree")
	end
	if target.worktree.main then
		return err("refusing to delete the base worktree " .. cli.name(target))
	end

	if target.worktree.current then
		local base = cli.base()
		if not base then
			return err("could not find the base worktree to switch to")
		end
		M.switch(cli.name(base))
	end

	local out = cli.run({ "remove", "--foreground", "--yes", "--format", "json", cli.name(target) }) --[[@as vim.SystemCompleted]]
	if out.code ~= 0 then
		return err(cli.output(out))
	end
	refetch()
	notify("deleted " .. cli.name(target))
end

--- Merge the current worktree into a target branch (picked when `opts.target` is missing), then
--- follow the target. Every other field is a `wt merge` flag (`no_remove`, `no_squash`, ...).
---@param opts? Worktrunk.MergeOpts
function M.merge(opts)
	opts = opts or {}

	local current = cli.current()
	if not current then
		return err("not inside a worktree")
	end
	if current.worktree.main then
		return err("already on the base worktree, nothing to merge")
	end

	if not opts.target then
		return lib.load("picker").pick({ title = "Merge " .. cli.name(current) .. " into" }, function(wt)
			M.merge(vim.tbl_extend("force", opts, { target = cli.name(wt) }))
		end)
	end

	-- where to land afterwards: the target's worktree, else the base one
	local destination = cli.find(opts.target) or cli.base()
	local source = current.worktree.path

	-- `wt merge` merges the branch of its working directory, and removes that worktree
	local flags = vim.tbl_extend("force", { yes = true }, opts, { target = false, format = "json" })
	local args = vim.list_extend({ "merge" }, cli.flags(flags))
	args[#args + 1] = opts.target
	local out = cli.run(args, source) --[[@as vim.SystemCompleted]]
	if out.code ~= 0 then
		return err(cli.output(out))
	end
	-- stale now; the switch below re-warms it
	cli.invalidate()

	-- the merged worktree is removed by a background job holding the repository locks: a switch
	-- on top of it races with `.git/index.lock`
	if (cli.decode(out) or {}).removed then
		vim.wait(5000, function()
			return vim.fn.isdirectory(source) == 0
		end, 50)
	end

	-- follow the target, from its directory: nvim's cwd may be the deleted worktree
	if destination then
		M.switch(cli.name(destination), { cwd = destination.worktree.path })
	end
	notify(("merged %s into %s"):format(cli.name(current), opts.target))
end

return M
