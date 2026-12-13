-- herdr (./default.nix): neovim's side of herdr, the terminal workspace manager it runs in. Every
-- exchange with herdr goes through the `herdr` global (types: ./_meta.lua). No plugin.
--   herdr.request(method, params, cb)   herdr's socket API: one JSON line each way
--                                       (`herdr api schema --json` lists the methods)
--   herdr.navigate(dir)                 the neighbor window, else herdr's neighbor pane
--                                       (`pane.focus_direction`); <C-arrows>
--   pane marker                         `<cache>/herdr.nvim/panes/<pane id>`, while neovim runs:
--                                       herdr's own <C-arrows> (`herdr-navigator dispatch`, the
--                                       herdr wrapper in the workbench repo) send the keys to
--                                       this pane instead of moving away from it
--   herdr-popupx follow                 on DirChanged: the scratch shells opened from this pane
--                                       (popupx, the same wrapper) cd along
--   herdr.session / workspace / tab / pane   where this neovim runs (../context-socket's path)
-- Only inside a herdr pane (`HERDR_ENV`, `HERDR_PANE_ID`); `herdr` is nil anywhere else.
local pane = vim.env.HERDR_PANE_ID
-- not a `return`: init.lua inlines this file in a `do ... end`, a return would end all of it
if vim.env.HERDR_ENV and pane and pane ~= "" then
	---@param name string
	---@return string?
	local function env(name)
		local value = vim.env[name]
		return value ~= "" and value or nil
	end

	local uv = vim.uv
	local TIMEOUT = 1000 -- ms for herdr to answer

	-- herdr sets HERDR_SOCKET_PATH in its panes; the rest is its default layout
	local function socket_path()
		local path = vim.env.HERDR_SOCKET_PATH
		if path and path ~= "" then
			return path
		end
		local base = vim.fs.joinpath(vim.env.HOME, ".config", "herdr")
		local session = vim.env.HERDR_SESSION
		if session and session ~= "" then
			return vim.fs.joinpath(base, "sessions", session, "herdr.sock")
		end
		return vim.fs.joinpath(base, "herdr.sock")
	end

	local SOCKET = socket_path()

	-- herdr names a session's socket `sessions/<name>/herdr.sock`; the default one has no name
	local session = env("HERDR_SESSION") or SOCKET:match("/sessions/([^/]+)/[^/]+$") or "default"
	local tab = env("HERDR_TAB_ID")
	-- ids are `<workspace>:<n>` (`w1S:t1`, `w1S:p1`)
	local workspace = env("HERDR_WORKSPACE_ID") or (tab or pane):match("^([^:]+):")

	---@type Herdr
	local M = { session = session, workspace = workspace, tab = tab, pane = pane, socket = SOCKET }
	_G.herdr = M

	---@param msg string
	---@param level? integer
	local function notify(msg, level)
		vim.notify("herdr: " .. msg, level or vim.log.levels.WARN)
	end

	-- [[ socket API ]]

	local seq = 0

	--- One request on its own connection. `cb(err, result)` runs on the main loop; without `cb` an
	--- error is notified.
	---@param method string
	---@param params? table
	---@param cb? fun(err: string?, result: table?)
	function M.request(method, params, cb)
		seq = seq + 1
		local payload = vim.json.encode({
			id = ("nvim:%d:%d"):format(uv.os_getpid(), seq),
			method = method,
			params = params or vim.empty_dict(),
		}) .. "\n"

		cb = cb or function(err)
			if err then
				notify(method .. ": " .. err)
			end
		end

		local pipe = assert(uv.new_pipe(false))
		local timer = assert(uv.new_timer())
		local chunks = {} ---@type string[]
		local done = false

		-- in a uv callback: only uv here, the answer is decoded on the main loop
		---@param err string?
		---@param line string?
		local function finish(err, line)
			if done then
				return
			end
			done = true
			timer:stop()
			timer:close()
			if not pipe:is_closing() then
				pipe:close()
			end
			vim.schedule(function()
				if err then
					return cb(err)
				end
				local ok, answer = pcall(vim.json.decode, line)
				if not ok or type(answer) ~= "table" then
					return cb("invalid answer: " .. tostring(line))
				end
				if answer.error then
					local e = answer.error
					return cb(type(e) == "table" and (e.message or e.code) or tostring(e))
				end
				cb(nil, answer.result or {})
			end)
		end

		timer:start(TIMEOUT, 0, function()
			finish("no answer from " .. SOCKET)
		end)
		pipe:connect(SOCKET, function(cerr)
			if cerr then
				return finish(("%s: %s"):format(SOCKET, cerr))
			end
			pipe:write(payload, function(werr)
				if werr then
					finish(werr)
				end
			end)
			pipe:read_start(function(rerr, data)
				if rerr then
					return finish(rerr)
				end
				if data then
					chunks[#chunks + 1] = data
				end
				local all = table.concat(chunks)
				local nl = all:find("\n", 1, true)
				if nl then
					finish(nil, all:sub(1, nl - 1))
				elseif not data then -- EOF: an answer without its newline, or none
					if all ~= "" then
						finish(nil, all)
					else
						finish("connection closed")
					end
				end
			end)
		end)
	end

	-- [[ navigation ]]

	local wincmd = { left = "h", down = "j", up = "k", right = "l" }

	--- The window in `dir`, or at the edge of the editor herdr's pane there (none: nothing moves).
	---@param dir "left"|"down"|"up"|"right"
	function M.navigate(dir)
		local win = vim.api.nvim_get_current_win()
		vim.cmd.wincmd(wincmd[dir])
		if vim.api.nvim_get_current_win() == win then
			M.request("pane.focus_direction", { pane_id = pane, direction = dir })
		end
	end

	wk.add({
		{
			"<C-Left>",
			function()
				M.navigate("left")
			end,
			mode = "n",
			desc = "Navigate left",
		},
		{
			"<C-Down>",
			function()
				M.navigate("down")
			end,
			mode = "n",
			desc = "Navigate down",
		},
		{
			"<C-Up>",
			function()
				M.navigate("up")
			end,
			mode = "n",
			desc = "Navigate up",
		},
		{
			"<C-Right>",
			function()
				M.navigate("right")
			end,
			mode = "n",
			desc = "Navigate right",
		},
	})

	-- [[ pane marker ]] read by herdr-navigator (os.UserCacheDir()/herdr.nvim/panes/<pane>)

	local cache = vim.env.XDG_CACHE_HOME
	local MARKERS = vim.fs.joinpath(
		cache and cache ~= "" and cache or vim.fs.joinpath(vim.env.HOME, ".cache"),
		"herdr.nvim",
		"panes"
	)
	local MARKER = vim.fs.joinpath(MARKERS, pane)
	M.marker = MARKER

	-- Only the neovim that created the marker removes it: one started in a :terminal of this one
	-- inherits the pane id, and leaves the marker of the outer one alone.
	local owned = false

	local function register()
		if owned or uv.fs_stat(MARKER) then
			return
		end
		vim.fn.mkdir(MARKERS, "p")
		local fd = uv.fs_open(MARKER, "wx", tonumber("644", 8)) -- fails if it exists
		if fd then
			uv.fs_close(fd)
			owned = true
		end
	end

	local group = vim.api.nvim_create_augroup("herdr", { clear = true })

	-- after the keymaps exist (which-key applies them on DeferredUIEnter): before, herdr would send
	-- <C-arrows> to a neovim without the maps. Never in a headless session.
	vim.api.nvim_create_autocmd("User", {
		group = group,
		pattern = "DeferredUIEnter",
		once = true,
		callback = function()
			register()
			-- removed meanwhile (an earlier neovim of this pane quitting): back on the next focus
			vim.api.nvim_create_autocmd("FocusGained", { group = group, callback = register })
		end,
	})

	vim.api.nvim_create_autocmd("VimLeavePre", {
		group = group,
		callback = function()
			if owned then
				uv.fs_unlink(MARKER)
			end
		end,
	})

	-- [[ herdr-popupx ]] the scratches marked `follow` whose last open came from this pane, and
	-- whose shell is idle, cd to neovim's new cwd (the pane's neovim is found on open through its
	-- context socket, ../context-socket)

	vim.api.nvim_create_autocmd("DirChanged", {
		group = group,
		desc = "cd the herdr-popupx scratches opened from this pane",
		callback = function()
			-- on the PATH herdr hands to its panes, when the herdr wrapper has scratches
			if vim.fn.executable("herdr-popupx") == 1 then
				pcall(vim.system, { "herdr-popupx", "follow", "--pane", pane, vim.v.event.cwd })
			end
		end,
	})
end
