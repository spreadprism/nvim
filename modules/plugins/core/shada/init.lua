-- One shada file per global cwd: <data>/myshada/<dir name>_<sha256 of the path, 8 chars>.shada
-- (the old config's names, so its histories carry over).
--
-- Neovim reads the shada file after init.lua: setting 'shadafile' here makes startup read the
-- cwd's file directly. A global `:cd` later (worktree switch, `:cd`) writes the current file, then
-- switches and merges in the new one. A `:cd` during startup (`nvim --workspace`, order 50100)
-- only switches: nothing is read yet.
local dir = vim.fs.joinpath(vim.fn.stdpath("data") --[[@as string]], "myshada")

---@param cwd string
---@return string
local function file_for(cwd)
	cwd = vim.fs.normalize(cwd)
	return vim.fs.joinpath(dir, vim.fs.basename(cwd) .. "_" .. vim.fn.sha256(cwd):sub(1, 8) .. ".shada")
end

---@param cwd string
local function use(cwd)
	local file = file_for(cwd)
	-- `-i NONE` / `-i <file>` on the command line, or already this one
	if vim.o.shadafile == file or (vim.o.shadafile ~= "" and not vim.startswith(vim.o.shadafile, dir)) then
		return
	end
	vim.fn.mkdir(dir, "p")
	local started = vim.v.vim_did_enter == 1
	if started and vim.o.shadafile ~= "" then
		-- the workspace being left keeps its history
		pcall(vim.cmd.wshada)
	end
	vim.o.shadafile = file
	if started and vim.uv.fs_stat(file) then
		pcall(vim.cmd.rshada)
	end
end

use(vim.fn.getcwd(-1, -1))

vim.api.nvim_create_autocmd("DirChanged", {
	group = vim.api.nvim_create_augroup("workspace_shada", { clear = true }),
	desc = "Use the shada file of the new global cwd",
	callback = function(args)
		-- a tab / window cwd is not a workspace change
		if args.match == "global" then
			use(vim.v.event.cwd or vim.fn.getcwd(-1, -1))
		end
	end,
})
