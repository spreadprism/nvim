-- worktrunk (./default.nix): git worktrees through the `wt` CLI, the old config's worktrunk.nvim
-- rebuilt as part of this config. Only this file is in init.lua: the `worktrunk` global loads
-- the parts it needs from the store on first use (`info.worktrunk.files`):
--   ./_cli.lua      `wt`, the cached `wt list`, the queries (list / base / current / find / name)
--   ./_actions.lua  switch / create / delete / merge (`:cd` + buffers + `User WorktrunkSwitch`)
--   ./_buffers.lua  the buffer list follows a switch
--   ./_picker.lua   snacks picker over the worktrees and branches
-- Types: ./_meta.lua.
local files = nixInfo({}, "info", "worktrunk", "files")

---@type table<string, table>
local loaded = {}

-- shared with the parts, passed as their `...`
local lib = {}

--- A part of worktrunk, loaded once.
---@param name "cli"|"actions"|"buffers"|"picker"
---@return table
function lib.load(name)
	if not loaded[name] then
		loaded[name] = assert(loadfile(files[name]))(lib)
	end
	return loaded[name]
end

---@param msg string
---@param level integer
function lib.notify(msg, level)
	vim.notify("worktrunk: " .. msg, level)
end

-- which part provides each field of the global
local api = {
	list = "cli",
	base = "cli",
	current = "cli",
	find = "cli",
	name = "cli",
	invalidate = "cli",
	prefetch = "cli",
	switch = "actions",
	create = "actions",
	delete = "actions",
	merge = "actions",
	pick = "picker",
}

---@type Worktrunk
_G.worktrunk = setmetatable({}, {
	__index = function(self, key)
		local part = api[key]
		if not part then
			return nil
		end
		local value = lib.load(part)[key]
		rawset(self, key, value)
		return value
	end,
})

-- warm the picker's query so even its first open is served from the cache (outside a
-- repository it fails silently and caches nothing)
vim.api.nvim_create_autocmd("User", {
	pattern = "DeferredUIEnter",
	once = true,
	callback = function()
		if vim.fn.executable("wt") == 1 then
			worktrunk.prefetch({ branches = true, remotes = true })
		end
	end,
})

wk.add({
	{ "<leader>g", group = "git" },
	{
		"<leader>gw",
		function()
			worktrunk.pick()
		end,
		mode = "n",
		desc = "Select worktree",
	},
	{
		"<leader>gW",
		function()
			local base = worktrunk.base()
			if base then
				worktrunk.switch(worktrunk.name(base))
			end
		end,
		mode = "n",
		desc = "Worktree (BASE)",
	},
	{
		"<leader>gc",
		function()
			worktrunk.create()
		end,
		mode = "n",
		desc = "Create worktree",
	},
	{
		"<leader>gC",
		function()
			local base = worktrunk.base()
			if base then
				worktrunk.create(nil, worktrunk.name(base))
			end
		end,
		mode = "n",
		desc = "Create worktree (BASE)",
	},
	{
		"<leader>gm",
		function()
			worktrunk.merge({ no_remove = true })
		end,
		mode = "n",
		desc = "Merge worktree (keep it)",
	},
	{
		"<leader>gM",
		function()
			worktrunk.merge()
		end,
		mode = "n",
		desc = "Merge worktree",
	},
	{
		"<leader>gx",
		function()
			worktrunk.delete()
		end,
		mode = "n",
		desc = "Delete worktree",
	},
})
