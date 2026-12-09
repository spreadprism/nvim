-- Workspace (./PLAN.md): the nearest `.nvim.lua` from the cwd upward is the workspace file,
-- plain lua that configures nvim for the project. It is run by our own loader (./_core.lua, not
-- 'exrc') if it is trusted (`:h trust`), and everything it does is undone before it runs again:
-- on `:WorkspaceReload` and when a global `:cd` leads to another workspace file.
-- Here: the `workspace` global, the triggers, the keymaps. The core is only loaded when a file
-- has to be run.
local info = nixInfo({}, "info", "workspace")
local NAME = ".nvim.lua"

-- `root`, `file`, `loaded`, `reload`: typed in ./_meta.lua (the library of `.nvim.lua` buffers)
---@type Workspace
_G.workspace = { loaded = false }

local core
local function get_core()
	if not core then
		core = assert(loadfile(info.core))({ info = info, workspace = workspace })
	end
	return core
end

-- The nearest workspace file from `dir` (default: the cwd) upward, and its size. A few stats:
-- this runs at startup.
---@param dir? string
---@return string? path
---@return integer? size
local function find(dir)
	dir = dir or vim.fn.getcwd()
	while true do
		local path = (dir == "/" and "" or dir) .. "/" .. NAME
		local stat = vim.uv.fs_stat(path)
		if stat and stat.type == "file" then
			return path, stat.size
		end
		local parent = vim.fn.fnamemodify(dir, ":h")
		if parent == dir then
			return nil
		end
		dir = parent
	end
end

--- Unload the workspace file, then run the one of the cwd.
---@param force? boolean also when it is the file already loaded
function workspace.reload(force)
	local file, size = find()
	if not force and file == workspace.file then
		return
	end
	if core then
		core.unload()
	end
	workspace.file = file
	workspace.root = file and vim.fn.fnamemodify(file, ":h") or nil
	-- an empty file only marks the root
	workspace.loaded = file ~= nil and size > 0 and get_core().load(file) or false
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

-- an edit makes the file untrusted: it is not run again until it is trusted again
vim.api.nvim_create_autocmd("BufWritePost", {
	group = group,
	pattern = NAME,
	desc = "the workspace file changed",
	callback = function(args)
		local saved = vim.uv.fs_realpath(vim.api.nvim_buf_get_name(args.buf))
		local file = find()
		if saved and file and saved == vim.uv.fs_realpath(file) then
			vim.notify(
				"workspace file saved: `:trust` it, then `:WorkspaceReload`",
				vim.log.levels.INFO,
				{ title = "Workspace" }
			)
		end
	end,
})

vim.api.nvim_create_user_command("WorkspaceReload", function()
	workspace.reload(true)
	local file = workspace.file and vim.fn.fnamemodify(workspace.file, ":~")
	if workspace.loaded then
		vim.notify("loaded " .. file, vim.log.levels.INFO, { title = "Workspace" })
	elseif file then
		vim.notify(file .. " was not run: empty, or not trusted (`:trust`)", vim.log.levels.WARN, { title = "Workspace" })
	else
		vim.notify("no " .. NAME .. " from the cwd upward", vim.log.levels.INFO, { title = "Workspace" })
	end
end, { desc = "Undo what the workspace file did, then run it again" })

-- The nearest workspace file between the buffer and the cwd, else the loaded one, else a new
-- one in the cwd.
local function edit()
	local cwd = vim.fn.getcwd()
	local name = vim.api.nvim_buf_get_name(0)
	local file
	if name ~= "" and vim.bo.buftype == "" then
		local found = find(vim.fn.fnamemodify(name, ":p:h"))
		if found and vim.startswith(found, cwd .. "/") then
			file = found
		end
	end
	vim.cmd.edit(vim.fn.fnameescape(file or workspace.file or cwd .. "/" .. NAME))
end

wk.add({
	{ "<leader>w", group = "workspace" },
	{ "<leader>wr", "<cmd>WorkspaceReload<cr>", mode = "n", desc = "Reload workspace file" },
	{ "<localleader><localleader>", edit, mode = "n", desc = "Open workspace file" },
})
