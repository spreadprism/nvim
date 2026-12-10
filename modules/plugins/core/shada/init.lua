-- One shada file per global cwd, inside it: <cwd>/.nvim/shada. `.nvim/` is created only when the
-- file is written (exit, a global `:cd`): starting nvim somewhere creates nothing.
--
-- Neovim reads the shada file after init.lua: setting 'shadafile' here makes startup read the
-- cwd's file directly. A global `:cd` later (worktree switch, `:cd`) writes the current file, then
-- switches and merges in the new one. A `:cd` during startup (`nvim --workspace`, order 50100)
-- only switches: nothing is read yet.
local SUFFIX = "/.nvim/shada"

---@param cwd string
---@return string
local function file_for(cwd)
	return vim.fs.normalize(cwd) .. SUFFIX
end

-- the directory of the current shada file, before neovim writes it (one syscall when it exists;
-- a cwd that is not writable: neovim reports it on write)
local function ensure_dir()
	local file = vim.o.shadafile
	if vim.endswith(file, SUFFIX) then
		vim.uv.fs_mkdir(vim.fs.dirname(file), 493) -- 0755
	end
end

---@param cwd string
local function use(cwd)
	local file = file_for(cwd)
	-- `-i NONE` / `-i <file>` on the command line, or already this one
	if vim.o.shadafile == file or (vim.o.shadafile ~= "" and not vim.endswith(vim.o.shadafile, SUFFIX)) then
		return
	end
	local started = vim.v.vim_did_enter == 1
	if started and vim.o.shadafile ~= "" then
		-- the workspace being left keeps its history
		ensure_dir()
		pcall(vim.cmd.wshada)
	end
	vim.o.shadafile = file
	if started and vim.uv.fs_stat(file) then
		pcall(vim.cmd.rshada)
	end
end

use(vim.fn.getcwd(-1, -1))

local group = vim.api.nvim_create_augroup("workspace_shada", { clear = true })

-- neovim writes the shada file after VimLeavePre
vim.api.nvim_create_autocmd("VimLeavePre", {
	group = group,
	desc = "Create the directory of the shada file before it is written",
	callback = ensure_dir,
})

vim.api.nvim_create_autocmd("DirChanged", {
	group = group,
	desc = "Use the shada file of the new global cwd",
	callback = function(args)
		-- a tab / window cwd is not a workspace change
		if args.match == "global" then
			use(vim.v.event.cwd or vim.fn.getcwd(-1, -1))
		end
	end,
})
