-- Workspace (./SKILL.md): the cwd's `.nvim.lua` is the workspace file, plain lua that configures
-- nvim for the project. Started with `nvim --workspace` (`vim.g.workspace_search_up`, set by the
-- wrapper: ./default.nix), the startup one is the nearest from the cwd upward instead (not above
-- `~` for a cwd under it), and the global cwd becomes its root; only at startup (./_startup.lua). It is run by our own loader (./_core.lua, not
-- 'exrc') if it is trusted (`:h trust`), and everything it does is undone before it runs again:
-- on `:WorkspaceReload` and when a global `:cd` leads to another workspace file.
-- Here: the `workspace` global, the triggers, the keymaps. The core is only loaded when a file
-- has to be run.
local info = nixInfo({}, "info", "workspace")
local NAME = ".nvim.lua"

-- `root`, `file`, `state`, `loaded`, `reload`: typed in ./_meta.lua (the library of `.nvim.lua`
-- buffers)
---@type Workspace
_G.workspace = { state = "none", loaded = false }

-- `User WorkspaceState` on every change: what shows the state (the statusline icon) follows it
---@param state WorkspaceState
local function set_state(state)
	workspace.state = state
	vim.api.nvim_exec_autocmds("User", { pattern = "WorkspaceState", modeline = false })
end

-- Whether `path` is in the trust database (`:trust`) with its current content: what
-- `vim.secure.read` checks, without its prompt. The only trust check: an untrusted file is not
-- run, the statusline shows it, nothing asks.
---@param path string
---@return boolean
local function is_trusted(path)
	local full = vim.uv.fs_realpath(path)
	if not full then
		return false
	end
	local db = io.open(vim.fn.stdpath("state") .. "/trust", "r")
	if not db then
		return false
	end
	local trusted
	for line in db:lines() do
		local hash, file = line:match("^(%S+) (.+)$")
		if file == full then
			trusted = hash
		end
	end
	db:close()
	local file = trusted and trusted ~= "!" and io.open(full, "rb")
	if not file then
		return false
	end
	local content = file:read("*a")
	file:close()
	return vim.fn.sha256(content) == trusted
end

local core
local function get_core()
	if not core then
		core = assert(loadfile(info.core))({ info = info, workspace = workspace, is_trusted = is_trusted })
	end
	return core
end

-- The workspace file of `dir` (default: the global cwd, not a `:tcd` / `:lcd` one: fyler `:tcd`s
-- to the tree it shows), and its size. `up`: the nearest one from `dir` upward, under `~` never
-- above it (a `.nvim.lua` there is not one of this project's). A few stats: this runs at startup.
---@param dir? string
---@param up? boolean
---@return string? path
---@return integer? size
local function find(dir, up)
	dir = dir or vim.fn.getcwd(-1, -1)
	local home = vim.uv.os_homedir()
	local top = home and (dir == home or vim.startswith(dir, home .. "/")) and home or nil
	while true do
		local path = (dir == "/" and "" or dir) .. "/" .. NAME
		local stat = vim.uv.fs_stat(path)
		if stat and stat.type == "file" then
			return path, stat.size
		end
		local parent = vim.fn.fnamemodify(dir, ":h")
		if not up or parent == dir or dir == top then
			return nil
		end
		dir = parent
	end
end

--- Unload the workspace file, then run the one of the cwd.
---@param force? boolean also when it is the file already loaded
---@param up? boolean search upward from the cwd, and make the root the cwd (`nvim --workspace`)
function workspace.reload(force, up)
	local file, size = find(nil, up)
	if not force and file == workspace.file then
		return
	end
	if core then
		core.unload()
	end
	workspace.file = file
	workspace.root = file and vim.fn.fnamemodify(file, ":h") or nil
	workspace.loaded = false
	-- the workspace root becomes the global cwd, before the file runs (it may use the cwd). Only
	-- with `--workspace`: otherwise the root is the cwd. Its `DirChanged` reloads nothing: the
	-- file found from there is this one.
	if workspace.root and workspace.root ~= vim.fn.getcwd(-1, -1) then
		vim.cmd.cd({ args = { vim.fn.fnameescape(workspace.root) }, mods = { silent = true } })
	end
	if not file then
		set_state("none")
	elseif size == 0 then
		-- an empty file only marks the root: nothing to trust or run
		set_state("loaded")
	else
		local state = get_core().load(file, function()
			set_state("running")
			-- the file runs synchronously: draw the state now (not at startup: nothing to draw yet)
			if vim.v.vim_did_enter == 1 then
				pcall(vim.cmd.redrawstatus)
			end
		end)
		workspace.loaded = state == "loaded"
		set_state(state)
	end
	if core then
		core.finish()
	end
end

--- The core (journal, trackers), loading it: for `:checkhealth workspace`.
workspace.core = get_core

local group = vim.api.nvim_create_augroup("workspace", { clear = true })

vim.api.nvim_create_autocmd("DirChanged", {
	group = group,
	desc = "run the workspace file of the new cwd",
	callback = function(args)
		-- only a global `:cd` changes workspace
		if args.match == "global" then
			vim.schedule(workspace.reload)
		end
	end,
})


-- An edit changes the file's hash, so it is not trusted any more. Saved from here, a file that
-- was trusted stays trusted: the new content is the user's own. One that was not (new, never
-- trusted, denied, changed outside nvim) still needs `:trust`.
vim.api.nvim_create_autocmd("BufWritePre", {
	group = group,
	pattern = NAME,
	desc = "remember whether the workspace file is trusted",
	callback = function(args)
		vim.b[args.buf].workspace_trusted = is_trusted(vim.api.nvim_buf_get_name(args.buf))
	end,
})

vim.api.nvim_create_autocmd("BufWritePost", {
	group = group,
	pattern = NAME,
	desc = "keep a trusted workspace file trusted",
	callback = function(args)
		local trusted = vim.b[args.buf].workspace_trusted
		vim.b[args.buf].workspace_trusted = nil
		if trusted then
			vim.secure.trust({ action = "allow", bufnr = args.buf })
			return
		end
		-- the loaded workspace file: what is applied is its previous content
		local saved = vim.uv.fs_realpath(vim.api.nvim_buf_get_name(args.buf))
		if saved and workspace.file and saved == vim.uv.fs_realpath(workspace.file) then
			set_state("untrusted")
		end
	end,
})

-- silent: the statusline icon shows the result (an error in the file is still notified)
vim.api.nvim_create_user_command("WorkspaceReload", function()
	workspace.reload(true)
end, { desc = "Undo what the workspace file did, then run it again" })

-- The file `:WorkspaceTrust` / `:WorkspaceUntrust` act on: the `.nvim.lua` of the current
-- buffer, else the workspace file of the cwd.
---@return string? path
---@return integer? bufnr when it is the current buffer
local function target()
	local name = vim.api.nvim_buf_get_name(0)
	if vim.fn.fnamemodify(name, ":t") == NAME then
		return name, vim.api.nvim_get_current_buf()
	end
	return (find())
end

-- whether `path` is the workspace file of the cwd
---@param path string
local function is_workspace_file(path)
	local file = find()
	local real = vim.uv.fs_realpath(path)
	return file ~= nil and real ~= nil and real == vim.uv.fs_realpath(file)
end

---@param message string
local function warn(message)
	vim.notify(message, vim.log.levels.WARN, { title = "Workspace" })
end

-- silent when they work, like the reload: the statusline icon shows the result
vim.api.nvim_create_user_command("WorkspaceTrust", function()
	local path, bufnr = target()
	if not path then
		return warn("no " .. NAME .. " to trust")
	end
	-- what gets trusted is what will be run: the file on disk
	if bufnr and vim.bo[bufnr].modified then
		return warn("save " .. NAME .. " before trusting it")
	end
	local ok, err = vim.secure.trust({ action = "allow", path = path })
	if not ok then
		return warn(err)
	end
	if is_workspace_file(path) then
		workspace.reload(true)
	end
end, { desc = "Trust the workspace file (the current buffer's, else the cwd's) and run it" })

vim.api.nvim_create_user_command("WorkspaceUntrust", function()
	local path = target()
	if not path then
		return warn("no " .. NAME .. " to untrust")
	end
	-- removed from the trust database (not denied): running it asks again
	local ok, err = vim.secure.trust({ action = "remove", path = path })
	if not ok then
		return warn(err)
	end
	if is_workspace_file(path) then
		-- what it did is undone (a `reload` would do the same, through a lookup of the file)
		if core then
			core.unload()
		end
		workspace.loaded = false
		set_state("untrusted")
		if core then
			core.finish()
		end
	end
end, { desc = "Remove the workspace file from the trust database and undo what it did" })

-- the notification level of each state: what needs action stands out
local info_levels = {
	none = vim.log.levels.INFO,
	loaded = vim.log.levels.INFO,
	running = vim.log.levels.INFO,
	untrusted = vim.log.levels.WARN,
	failed = vim.log.levels.ERROR,
}

vim.api.nvim_create_user_command("WorkspaceInfo", function()
	local state = workspace.state
	local lines = { "state: " .. state }
	if workspace.file then
		lines[#lines + 1] = "file: " .. vim.fn.fnamemodify(workspace.file, ":~")
	else
		lines[#lines + 1] = ("no %s in %s"):format(NAME, vim.fn.fnamemodify(vim.fn.getcwd(-1, -1), ":~"))
	end
	if state == "untrusted" then
		lines[#lines + 1] = "open it, `:WorkspaceTrust` (<localleader>t)"
	end
	vim.notify(table.concat(lines, "\n"), info_levels[state] or vim.log.levels.INFO, { title = "Workspace" })
end, { desc = "Show the state and path of the workspace file" })

-- The nearest workspace file from the buffer's directory up to the (global) cwd, never above
-- it; else a new one in the cwd. Same rule as `<leader>we` (plugins/core/direnv).
local function edit()
	local cwd = vim.fn.getcwd(-1, -1)
	local name = vim.api.nvim_buf_get_name(0)
	local file
	if name ~= "" and vim.bo.buftype == "" then
		local dir = vim.fs.dirname(vim.fn.fnamemodify(name, ":p"))
		if dir == cwd or vim.startswith(dir, cwd .. "/") then
			-- `stop` itself is not searched: the cwd's parent, so the cwd is
			file = vim.fs.find(NAME, { path = dir, upward = true, stop = vim.fs.dirname(cwd), type = "file" })[1]
		end
	end
	vim.cmd.edit(vim.fn.fnameescape(file or cwd .. "/" .. NAME))
end

wk.add({
	{ "<leader>w", group = "workspace" },
	{ "<leader>ww", edit, mode = "n", desc = "Open workspace file" },
})

-- only in the buffer of a workspace file
vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, {
	group = group,
	pattern = NAME,
	desc = "keymaps of a workspace file",
	callback = function(args)
		wk.add({
			{
				"<localleader>r",
				"<cmd>WorkspaceReload<cr>",
				mode = "n",
				desc = "Reload workspace file",
				buffer = args.buf,
			},
			{
				"<localleader>t",
				"<cmd>WorkspaceTrust<cr>",
				mode = "n",
				desc = "Trust workspace file",
				buffer = args.buf,
			},
			{
				"<localleader>u",
				"<cmd>WorkspaceUntrust<cr>",
				mode = "n",
				desc = "Untrust workspace file",
				buffer = args.buf,
			},
		})
	end,
})
