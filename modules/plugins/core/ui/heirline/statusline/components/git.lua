-- Git: branch of the drawn buffer's repository (the cwd's for special buffers), then the
-- buffer's `(+1-2~3)` line counts when gitsigns provides them.
--
-- The branch is read from `.git/HEAD`, never by running git. It is cached per directory;
-- the cache is dropped by a file watcher on the git dir (branch switch from anywhere) and by
-- the autocmds below. Per redraw the cost is one table lookup.

--- The git dir of a work tree. In a worktree / submodule `.git` is a file holding
--- `gitdir: <path>` (possibly relative).
---@param root string work tree root
---@return string?
local function resolve_git_dir(root)
	local git_path = vim.fs.joinpath(root, ".git")
	local stat = vim.uv.fs_stat(git_path)
	if not stat then
		return nil
	end
	if stat.type == "directory" then
		return git_path
	end
	local line = vim.fn.readfile(git_path)[1] or ""
	local git_dir = line:match("^gitdir:%s*(.-)%s*$")
	if not git_dir or git_dir == "" then
		return nil
	end
	if not vim.startswith(git_dir, "/") then
		git_dir = vim.fs.normalize(vim.fs.joinpath(root, git_dir))
	end
	return git_dir
end

--- Branch name, or the short sha of a detached HEAD.
---@param git_dir string
---@return string?
local function head_of(git_dir)
	local ref = vim.fn.readfile(vim.fs.joinpath(git_dir, "HEAD"))[1] or ""
	return ref:match("ref: refs/heads/(.+)") or ref:match("^(%x%x%x%x%x%x%x)%x*$")
end

---@type table<string, { git_dir: string|false, branch: string|false }> by directory
local cache = {}
---@type table<string, uv.uv_fs_event_t> by git dir
local watchers = {}

--- Watch a git dir's HEAD: a branch switch made by any tool refreshes the bar.
---@param git_dir string
local function watch_head(git_dir)
	if watchers[git_dir] then
		return
	end
	local watcher = vim.uv.new_fs_event()
	if not watcher then
		return
	end
	watchers[git_dir] = watcher
	watcher:start(git_dir, {}, function(err, filename)
		-- git writes HEAD.lock then renames it
		if err or (filename and filename ~= "HEAD" and filename ~= "HEAD.lock") then
			return
		end
		vim.schedule(function()
			for dir, entry in pairs(cache) do
				if entry.git_dir == git_dir then
					cache[dir] = nil
				end
			end
			heirline.redraw()
		end)
	end)
end

---@param dir string
---@return string?
local function branch_of_dir(dir)
	local entry = cache[dir]
	if not entry then
		local dot_git = vim.fs.find(".git", { path = dir, upward = true, limit = 1 })[1]
		local git_dir = dot_git and resolve_git_dir(vim.fs.dirname(dot_git))
		entry = { git_dir = git_dir or false, branch = git_dir and head_of(git_dir) or false }
		cache[dir] = entry
		if git_dir then
			watch_head(git_dir)
		end
	end
	return entry.branch or nil
end

---@param bufnr integer
---@return string?
local function branch_of_buf(bufnr)
	local dir
	if vim.bo[bufnr].filetype == "fyler_finder" then
		-- the directory fyler shows (its root)
		local ok, fyler = pcall(require, "fyler")
		dir = ok and fyler.getcwd() or nil
	elseif vim.bo[bufnr].buftype == "" then
		local name = vim.api.nvim_buf_get_name(bufnr)
		dir = name ~= "" and vim.fs.dirname(name) or nil
	end
	-- special and unnamed buffers (explorer, terminal, ...) describe the workspace: use the
	-- window's cwd, which follows `tcd` / `lcd`
	return branch_of_dir(dir and vim.fs.normalize(dir) or vim.fn.getcwd())
end

-- a cwd change may point at another work tree, a write / rename may create or move a file
local group = vim.api.nvim_create_augroup("statusline_git", { clear = true })
vim.api.nvim_create_autocmd({ "DirChanged", "BufFilePost", "BufWritePost" }, {
	group = group,
	callback = function()
		cache = {}
	end,
})

-- gitsigns updated a buffer's `gitsigns_status_dict` (the counts below); it never redraws
vim.api.nvim_create_autocmd("User", {
	group = group,
	pattern = "GitSignsUpdate",
	callback = heirline.redraw,
})

---@param self Bar
local function has_counts(self)
	return self.added > 0 or self.removed > 0 or self.changed > 0
end

heirline.components.git = {
	---@param self Bar
	init = function(self)
		self.branch = branch_of_buf(self.bufnr)
	end,
	{ -- not in a repository: dimmed icon
		condition = function(self)
			return not self.branch
		end,
		provider = "\u{f418} ",
		hl = "Comment",
	},
	{
		condition = function(self)
			return self.branch
		end,
		---@param self Bar
		hl = function(self)
			return { fg = self.mode_color() }
		end,
		{ provider = "\u{f418} " },
		{
			provider = function(self)
				return self.branch
			end,
			hl = { bold = true },
		},
		{ -- gitsigns line counts of the buffer, nothing without gitsigns
			---@param self Bar
			init = function(self)
				local status = vim.b[self.bufnr].gitsigns_status_dict or {}
				self.added = status.added or 0
				self.removed = status.removed or 0
				self.changed = status.changed or 0
			end,
			{ condition = has_counts, provider = "(" },
			{
				condition = function(self)
					return self.added > 0
				end,
				provider = function(self)
					return "+" .. self.added
				end,
				hl = { fg = "green" },
			},
			{
				condition = function(self)
					return self.removed > 0
				end,
				provider = function(self)
					return "-" .. self.removed
				end,
				hl = { fg = "red" },
			},
			{
				condition = function(self)
					return self.changed > 0
				end,
				provider = function(self)
					return "~" .. self.changed
				end,
				hl = { fg = "blue" },
			},
			{ condition = has_counts, provider = ")" },
		},
		{ provider = " ┃ " },
	},
}
