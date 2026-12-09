-- worktrunk (./init.lua): the `wt` binary, a stale-while-revalidate cache over `wt list`, and
-- the read-only queries over it. Loaded on first use by ./init.lua (`lib.load("cli")`).
--
-- Cache reads always answer from the store, even past the TTL; a stale hit starts one
-- background refresh. Only a cold miss blocks. Entries are keyed by the query: the cwd (`current`
-- depends on it) and the flags that change the rows (`branches`, `remotes`, `full`).
local lib = ...

local M = {}

-- ms a cached `wt list` stays fresh
local TTL = 5000

---@class worktrunk.Query
---@field cwd? string directory `wt` runs from (default: nvim's cwd)
---@field branches? boolean include branches without a worktree
---@field remotes? boolean include remote branches
---@field full? boolean forge data (PR numbers, CI): slow

--- Run `wt <args>` from `cwd`. Synchronous (returns the result) without `on_exit`. A missing
--- binary is a failed run, not an error.
---@param args string[]
---@param cwd? string
---@param on_exit? fun(out: vim.SystemCompleted) on the main loop
---@return vim.SystemCompleted?
function M.run(args, cwd, on_exit)
	local cmd = vim.list_extend({ "wt" }, args)
	local cb = on_exit and vim.schedule_wrap(on_exit)
	local ok, proc = pcall(vim.system, cmd, { text = true, cwd = cwd }, cb)
	if not ok then
		local out = { code = 127, signal = 0, stdout = "", stderr = tostring(proc) }
		if cb then
			return cb(out)
		end
		return out
	end
	if not cb then
		return proc:wait()
	end
end

--- `{ no_remove = true, stage = "all" }` -> `--no-remove --stage all` (one `wt` flag per field)
---@param opts table<string, boolean|string|number>
---@return string[]
function M.flags(opts)
	local args = {}
	for key, value in pairs(opts) do
		local flag = "--" .. key:gsub("_", "-")
		if value == true then
			args[#args + 1] = flag
		elseif type(value) == "string" or type(value) == "number" then
			vim.list_extend(args, { flag, tostring(value) })
		end
	end
	return args
end

--- The message of a failed run: stderr, else stdout.
---@param out vim.SystemCompleted
---@return string
function M.output(out)
	local text = (out.stderr or "") ~= "" and out.stderr or out.stdout or ""
	return vim.trim(text)
end

--- First line of stdout as JSON (`--format json` commands).
---@param out vim.SystemCompleted
---@return table?
function M.decode(out)
	local ok, value = pcall(vim.json.decode, vim.split(vim.trim(out.stdout or ""), "\n")[1])
	return ok and type(value) == "table" and value or nil
end

--------------------------------------------------------------------------------
-- `wt list`, cached
--------------------------------------------------------------------------------

---@param q worktrunk.Query
---@return string[]
local function list_args(q)
	local args = { "list", "--format", "json", "--config-set", "list.json-schema=2" }
	for _, flag in ipairs({ "branches", "remotes", "full" }) do
		if q[flag] then
			args[#args + 1] = "--" .. flag
		end
	end
	return args
end

---@param out vim.SystemCompleted
---@return Worktrunk.List?, string?
local function decode_list(out)
	if out.code ~= 0 then
		return nil, out.stderr ~= "" and out.stderr or ("wt list exited with %d"):format(out.code)
	end
	local ok, value = pcall(vim.json.decode, out.stdout, { luanil = { object = true, array = true } })
	if not ok then
		return nil, "failed to decode wt list output: " .. tostring(value)
	end
	return value, nil
end

---@type table<string, { envelope: Worktrunk.List, at: integer }>
local store = {}
-- keys with a background fetch in flight, and the callbacks waiting for it
---@type table<string, true>
local pending = {}
---@type table<string, fun(envelope: Worktrunk.List)[]>
local waiting = {}
-- bumped by `invalidate`: an older background result is thrown away
local generation = 0

---@param q? worktrunk.Query
---@return string
local function key(q)
	q = q or {}
	return table.concat({
		vim.fs.normalize(q.cwd or vim.fn.getcwd()),
		q.branches and "branches" or "",
		q.remotes and "remotes" or "",
		q.full and "full" or "",
	}, "|")
end

---@param q? worktrunk.Query
---@param on_refresh? fun(envelope: Worktrunk.List)
local function fetch_in_background(q, on_refresh)
	q = q or {}
	local k = key(q)
	if on_refresh then
		waiting[k] = waiting[k] or {}
		table.insert(waiting[k], on_refresh)
	end
	if pending[k] then
		return
	end
	pending[k] = true

	local gen = generation
	M.run(list_args(q), q.cwd, function(out)
		if gen ~= generation then
			return
		end
		pending[k] = nil
		local callbacks = waiting[k]
		waiting[k] = nil
		local envelope = decode_list(out)
		if not envelope then
			return -- the stale entry survives, the next stale read retries
		end
		store[k] = { envelope = envelope, at = vim.uv.now() }
		for _, callback in ipairs(callbacks or {}) do
			callback(envelope)
		end
	end)
end

--- Blocking fetch, replacing the cached entry. Failures are never cached.
---@param q? worktrunk.Query
---@return Worktrunk.List?, string?
function M.refresh(q)
	q = q or {}
	local envelope, err = decode_list(M.run(list_args(q), q.cwd) --[[@as vim.SystemCompleted]])
	if envelope then
		store[key(q)] = { envelope = envelope, at = vim.uv.now() }
	end
	return envelope, err
end

--- The envelope of `q`: a cold miss blocks once, a stale hit is served and refreshed in the
--- background (`on_refresh` runs when it lands).
---@param q? worktrunk.Query
---@param on_refresh? fun(envelope: Worktrunk.List)
---@return Worktrunk.List?, string?
function M.get(q, on_refresh)
	local entry = store[key(q)]
	if not entry then
		return M.refresh(q)
	end
	if vim.uv.now() - entry.at >= TTL then
		fetch_in_background(q, on_refresh)
	end
	return entry.envelope, nil
end

--- Warm the entry of `q` in the background, whatever its age. Errors are swallowed.
---@param q? worktrunk.Query
function M.prefetch(q)
	fetch_in_background(q)
end

--- Drop every entry and discard the fetches in flight.
function M.invalidate()
	store, pending, waiting = {}, {}, {}
	generation = generation + 1
end

--------------------------------------------------------------------------------
-- queries
--------------------------------------------------------------------------------

--- The label a worktree is addressed by: its branch, or its path when detached.
---@param wt Worktrunk.Worktree
---@return string
function M.name(wt)
	return wt.branch or (wt.worktree and wt.worktree.path) or "(detached)"
end

--- Every row of `wt list`, branches without a worktree included when asked.
---@param q? worktrunk.Query
---@return Worktrunk.Worktree[]
function M.all(q)
	local envelope, err = M.get(q)
	if not envelope then
		lib.notify(err or "could not list worktrees", vim.log.levels.ERROR)
		return {}
	end
	return envelope.items
end

--- The rows backed by a worktree on disk.
---@param q? worktrunk.Query
---@return Worktrunk.Worktree[]
function M.list(q)
	return vim.tbl_filter(function(item)
		return item.worktree ~= nil
	end, M.all(q))
end

--- The repository's primary worktree.
---@param q? worktrunk.Query
---@return Worktrunk.Worktree?
function M.base(q)
	for _, wt in ipairs(M.list(q)) do
		if wt.worktree.main then
			return wt
		end
	end
end

--- The worktree nvim is in (or the one holding `q.cwd`).
---@param q? worktrunk.Query
---@return Worktrunk.Worktree?
function M.current(q)
	for _, wt in ipairs(M.list(q)) do
		if wt.worktree.current then
			return wt
		end
	end
end

--- A *local* branch by name, worktree or not: what `wt switch --create` would collide with.
---@param branch string
---@return Worktrunk.Worktree?
function M.branch(branch)
	for _, wt in ipairs(M.all({ branches = true })) do
		if wt.branch == branch and wt.remote == nil then
			return wt
		end
	end
end

--- A worktree by branch name or by path.
---@param name string
---@return Worktrunk.Worktree?
function M.find(name)
	local target = vim.fs.normalize(name)
	for _, wt in ipairs(M.list()) do
		if wt.branch == name or vim.fs.normalize(wt.worktree.path) == target then
			return wt
		end
	end
end

return M
