-- direnv (./default.nix): the environment of the cwd's `.envrc`, applied to neovim itself
-- (`vim.env`, so every job, terminal and LSP server started afterwards gets it).
--   `direnv export json`    the diff to apply; its `DIRENV_DIFF` lets the next export undo it,
--                           so a global `:cd` out of the project unloads the env
--   `direnv status --json`  whether there is an `.envrc` and whether it is allowed
--   `direnv watch-print`    the files the env depends on (`.envrc`, the allow files, `flake.nix`
--                           with nix-direnv, ...): watched, a change reloads
-- `direnv.state` + `User DirenvState` feed the statusline icon. A save of an allowed `.envrc`
-- allows the new content. Everything is async: nothing waits for a slow `.envrc` (nix).
local NAME = ".envrc"

---@type Direnv
_G.direnv = { state = "none" }

local enabled = vim.fn.executable("direnv") == 1

-- The wrapper's PATH suffix (./default.nix). A revert of the inherited `DIRENV_DIFF` sets PATH
-- back to the shell's, without it: put the missing entries back at the end, as the wrapper does.
local nix_path = vim.split(nixInfo("", "info", "direnv", "path"), ":", { trimempty = true })

local function restore_path()
	local entries = vim.split(vim.env.PATH or "", ":", { trimempty = true })
	local present = {} ---@type table<string, true>
	for _, entry in ipairs(entries) do
		present[entry] = true
	end
	for _, entry in ipairs(nix_path) do
		if not present[entry] then
			present[entry] = true
			entries[#entries + 1] = entry
		end
	end
	vim.env.PATH = table.concat(entries, ":")
end

-- `User DirenvState`: the state, the file, or the environment changed
local function fire()
	vim.api.nvim_exec_autocmds("User", { pattern = "DirenvState", modeline = false })
end

---@param state DirenvState
---@param file? string
local function set_state(state, file)
	if direnv.state == state and direnv.file == file then
		return
	end
	direnv.state, direnv.file = state, file
	-- the workspace exposes it too (plugins/core/workspace): async, so the global exists by now
	if _G.workspace then
		workspace.envrc = file
	end
	fire()
end

-- `cmd` from `cwd`, `cb` on the main loop. A missing binary is a failed run, not an error.
---@param cmd string[]
---@param cwd? string
---@param cb fun(out: vim.SystemCompleted)
local function run(cmd, cwd, cb)
	local ok, err = pcall(vim.system, cmd, { cwd = cwd, text = true }, vim.schedule_wrap(cb))
	if not ok then
		cb({ code = 127, signal = 0, stdout = "", stderr = tostring(err) })
	end
end

---@param text? string
---@return string
local function clean(text)
	return vim.trim((text or ""):gsub("\27%[[%d;]*m", ""))
end

---@param stdout? string
---@return table?
local function decode(stdout)
	if not stdout or not stdout:match("%S") then
		return nil
	end
	local ok, value = pcall(vim.json.decode, stdout)
	return ok and type(value) == "table" and value or nil
end

-- The `.envrc` direnv finds from `cwd` (`foundRC`: `path`, `allowed` 0 = allowed, 1 = not yet,
-- 2 = denied), or nil.
---@param cwd string
---@param cb fun(found: { path: string, allowed: integer }?)
local function status(cwd, cb)
	run({ "direnv", "status", "--json" }, cwd, function(out)
		local found = vim.tbl_get(decode(out.stdout) or {}, "state", "foundRC")
		cb(type(found) == "table" and found or nil)
	end)
end

-- [[ watchers ]]

local watchers = {} ---@type uv.uv_fs_event_t[]
local suspended = false -- while `.envrc` is being re-allowed: its own write must not reload
local debounce = assert(vim.uv.new_timer())

local function schedule_reload()
	if suspended then
		return
	end
	debounce:stop()
	debounce:start(
		200,
		0,
		vim.schedule_wrap(function()
			direnv.reload()
		end)
	)
end

-- Watch the parent directories (a file replaced by a rename would lose a watcher on itself),
-- keeping the events of the files listed. `cwd/.envrc` always: one being created loads.
---@param cwd string
---@param paths string[]
local function watch(cwd, paths)
	for _, handle in ipairs(watchers) do
		handle:stop()
		handle:close()
	end
	watchers = {}
	local dirs = {} ---@type table<string, table<string, true>>
	for _, path in ipairs(vim.list_extend({ cwd .. "/" .. NAME }, paths)) do
		local dir, name = vim.fs.dirname(path), vim.fs.basename(path)
		dirs[dir] = dirs[dir] or {}
		dirs[dir][name] = true
	end
	for dir, names in pairs(dirs) do
		local handle = vim.uv.new_fs_event()
		if handle then
			local ok = handle:start(dir, {}, function(err, name)
				if not err and names[name] then
					schedule_reload()
				end
			end)
			if ok then
				watchers[#watchers + 1] = handle
			else
				handle:close() -- the directory does not exist (yet)
			end
		end
	end
end

-- [[ load ]]

local busy, again = false, nil ---@type boolean, { force: boolean }?

--- Apply the env of the cwd's `.envrc` (unloading the previous one), then watch what it
--- depends on. `force`: `direnv reload` first, re-evaluating it even when nothing changed.
---@param force? boolean
function direnv.reload(force)
	if not enabled then
		return
	end
	if busy then
		again = { force = force or (again and again.force) or false }
		return
	end
	busy = true
	local cwd = vim.fn.getcwd(-1, -1)
	local previous = { state = direnv.state, file = direnv.file }

	local function finish(state, file)
		set_state(state, file)
		run({ "direnv", "watch-print" }, cwd, function(out)
			watch(cwd, out.code == 0 and vim.split(clean(out.stdout), "\n", { trimempty = true }) or {})
			busy = false
			if again then
				local next = again
				again = nil
				direnv.reload(next.force)
			end
		end)
	end

	local function export(found)
		run({ "direnv", "export", "json" }, cwd, function(out)
			-- also on a failure: the diff then unloads the previous env (and watches the file)
			local diff = decode(out.stdout)
			for key, value in pairs(diff or {}) do
				vim.env[key] = value ~= vim.NIL and value or nil
			end
			if diff and diff.PATH ~= nil then
				restore_path()
			end
			if diff then
				fire()
			end
			if not found then
				direnv.error = nil
				return finish("none")
			elseif found.allowed ~= 0 then
				direnv.error = nil
				return finish("blocked", found.path)
			elseif out.code ~= 0 then
				direnv.error = clean(out.stderr)
				vim.notify(direnv.error, vim.log.levels.ERROR, { title = "direnv" })
				return finish("failed", found.path)
			end
			-- nothing to apply: unchanged since the last export, which may have failed
			if not diff and previous.state == "failed" and previous.file == found.path then
				return finish("failed", found.path)
			end
			direnv.error = nil
			finish("loaded", found.path)
		end)
	end

	status(cwd, function(found)
		if found and found.allowed == 0 then
			set_state("running", found.path)
			-- the env runs synchronously in direnv, but the statusline only redraws on its own
			pcall(vim.cmd.redrawstatus)
		end
		if force and found then
			run({ "direnv", "reload" }, cwd, function()
				export(found)
			end)
		else
			export(found)
		end
	end)
end

-- [[ triggers ]]

local group = vim.api.nvim_create_augroup("direnv", { clear = true })

-- The first load waits for UIEnter: spawning `direnv` costs ~3 ms, off the startup path. Until
-- then a global `:cd` (`nvim --workspace`) has nothing to do: the first load reads the cwd of
-- that moment. Headless: no UI, no first load (as before), `:cd`s load.
local headless = vim.list_contains(vim.v.argv, "--headless")
local started = headless

vim.api.nvim_create_autocmd("DirChanged", {
	group = group,
	desc = "load the env of the new cwd",
	callback = function(args)
		-- only a global `:cd`, like the workspace (fyler `:tcd`s to the tree it shows)
		if args.match == "global" and started then
			vim.schedule(direnv.reload)
		end
	end,
})

-- Saving an allowed `.envrc` allows its new content: the change is the user's own. One that
-- was not allowed (new, denied, changed outside nvim) still needs `:DirenvAllow`.
vim.api.nvim_create_autocmd("BufWritePre", {
	group = group,
	pattern = NAME,
	desc = "remember whether the .envrc is allowed",
	callback = function(args)
		if not enabled then
			return
		end
		local path = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(args.buf), ":p")
		local ok, out = pcall(function()
			return vim.system({ "direnv", "status", "--json" }, { cwd = vim.fs.dirname(path), text = true }):wait(2000)
		end)
		local found = ok and vim.tbl_get(decode(out.stdout) or {}, "state", "foundRC")
		vim.b[args.buf].direnv_allowed = type(found) == "table"
			and found.allowed == 0
			and vim.uv.fs_realpath(found.path) == vim.uv.fs_realpath(path)
	end,
})

vim.api.nvim_create_autocmd("BufWritePost", {
	group = group,
	pattern = NAME,
	desc = "keep an allowed .envrc allowed",
	callback = function(args)
		local allowed = vim.b[args.buf].direnv_allowed
		vim.b[args.buf].direnv_allowed = nil
		if not enabled then
			return
		elseif not allowed then
			return direnv.reload()
		end
		suspended = true
		debounce:stop()
		run({ "direnv", "allow", vim.api.nvim_buf_get_name(args.buf) }, nil, function()
			suspended = false
			direnv.reload()
		end)
	end,
})

if enabled and not headless then
	vim.api.nvim_create_autocmd("UIEnter", {
		group = group,
		once = true,
		desc = "first load of the cwd's env",
		callback = function()
			started = true
			vim.schedule(direnv.reload)
		end,
	})
end

-- [[ commands ]]

---@param message string
local function warn(message)
	vim.notify(message, vim.log.levels.WARN, { title = "direnv" })
end

-- The `.envrc` `:DirenvAllow` / `:DirenvDeny` act on: the current buffer's, else the cwd's.
---@return string? path
---@return integer? bufnr when it is the current buffer
local function target()
	local name = vim.api.nvim_buf_get_name(0)
	if vim.fs.basename(name) == NAME then
		return name, vim.api.nvim_get_current_buf()
	end
	return direnv.file
end

---@param action "allow" | "deny"
local function permit(action)
	if not enabled then
		return warn("direnv is not installed")
	end
	local path, bufnr = target()
	if not path then
		return warn(("no %s to %s"):format(NAME, action))
	end
	-- what gets allowed is what direnv will run: the file on disk
	if action == "allow" and bufnr and vim.bo[bufnr].modified then
		return warn("save " .. NAME .. " before allowing it")
	end
	run({ "direnv", action, path }, nil, function(out)
		if out.code ~= 0 then
			return warn(clean(out.stderr))
		end
		direnv.reload()
	end)
end

-- silent when they work: the statusline icon shows the result (a failing `.envrc` is notified)
vim.api.nvim_create_user_command("DirenvReload", function()
	direnv.reload(true)
end, { desc = "Re-evaluate the cwd's .envrc" })

vim.api.nvim_create_user_command("DirenvAllow", function()
	permit("allow")
end, { desc = "Allow the .envrc (the current buffer's, else the cwd's) and load it" })

vim.api.nvim_create_user_command("DirenvDeny", function()
	permit("deny")
end, { desc = "Deny the .envrc (the current buffer's, else the cwd's) and unload its env" })

local levels = {
	none = vim.log.levels.INFO,
	loaded = vim.log.levels.INFO,
	running = vim.log.levels.INFO,
	blocked = vim.log.levels.WARN,
	failed = vim.log.levels.ERROR,
}

vim.api.nvim_create_user_command("DirenvInfo", function()
	local lines = { "state: " .. direnv.state }
	if direnv.file then
		lines[#lines + 1] = "file: " .. vim.fn.fnamemodify(direnv.file, ":~")
	else
		lines[#lines + 1] = ("no %s from %s"):format(NAME, vim.fn.fnamemodify(vim.fn.getcwd(-1, -1), ":~"))
	end
	if direnv.state == "blocked" then
		lines[#lines + 1] = "open it, `:DirenvAllow` (<localleader>t)"
	elseif direnv.error then
		lines[#lines + 1] = direnv.error
	end
	if not enabled then
		lines = { "direnv is not installed" }
	end
	vim.notify(table.concat(lines, "\n"), levels[direnv.state] or vim.log.levels.INFO, { title = "direnv" })
end, { desc = "Show the state and path of the .envrc" })

-- The nearest `.envrc` from the buffer's directory up to the (global) cwd, never above it (not
-- `direnv.file`: direnv searches above the cwd); else a new one in the cwd. Same rule as
-- `<leader>ww` (plugins/core/workspace).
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

-- in the workspace group (plugins/core/workspace: <leader>ww is the workspace file)
wk.add({
	{ "<leader>we", edit, mode = "n", desc = "Open .envrc" },
})

-- only in the buffer of an `.envrc`, like the workspace file's
vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, {
	group = group,
	pattern = NAME,
	desc = "keymaps of an .envrc",
	callback = function(args)
		wk.add({
			{ "<localleader>r", "<cmd>DirenvReload<cr>", mode = "n", desc = "Reload .envrc", buffer = args.buf },
			{ "<localleader>t", "<cmd>DirenvAllow<cr>", mode = "n", desc = "Allow .envrc", buffer = args.buf },
			{ "<localleader>u", "<cmd>DirenvDeny<cr>", mode = "n", desc = "Deny .envrc", buffer = args.buf },
		})
	end,
})
