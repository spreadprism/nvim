-- context-socket (./default.nix): what the editor shows, for pi, on a socket that can only be
-- read. Served from lua (`vim.uv` pipe), not neovim's RPC socket (which can run anything): a
-- fixed set of queries, none of them writes, moves the cursor or evaluates anything.
-- One socket per neovim, named after where it runs in herdr (the `herdr` global, ../herdr), so a
-- tab can hold several:
--   $XDG_RUNTIME_DIR/nvim-context/<session>/<workspace>/<tab>/<pane>.sock
--   $XDG_RUNTIME_DIR/nvim-context/<session>/<workspace>/<tab>/last
--        -> `<pane>.sock` of the neovim of that tab that had focus last
--   $XDG_RUNTIME_DIR/nvim-context/last
--        -> `<session>/<workspace>/<tab>/<pane>.sock` of the neovim that had focus last
-- Ids as herdr gives them (`default`, `w1S`, `w1S:t1`, `w1S:p1`), characters outside
-- `[A-Za-z0-9._-]` replaced by `_` (`w1S_t1`). Every directory is 0700, the socket 0600.
-- One JSON object per line each way, one request per connection:
--   {"q":"context"}                     cwd, branch, current buffer, cursor, selection, buffers
--   {"q":"diagnostics"[,"path":p]}      diagnostics of every loaded buffer (or of `p`)
--   {"q":"buffer","path":p[,"from":n][,"to":n]}   lines of a loaded file buffer, unsaved
--                                                 changes included
--   {"q":"dirs"}                        cwd, and the dir of the current buffer (null without
--                                       one; an oil buffer's is the dir it shows)
-- Lines and columns are 1-based (columns in bytes), `to` is inclusive. Errors: {"error":"..."}.
-- `vim.g.context_socket` = { path, state = "serving" | "taken" | "error", error? } for
-- `:checkhealth context-socket`.
local runtime = vim.env.XDG_RUNTIME_DIR
local pane = vim.env.HERDR_PANE_ID
-- not a `return`: init.lua inlines this file in a `do ... end`, a return would end all of it
if vim.env.HERDR_ENV and pane and pane ~= "" and runtime and runtime ~= "" then
	local uv = vim.uv
	local ROOT = runtime .. "/nvim-context"
	local ROOT_LAST = ROOT .. "/last"
	-- set by locate() (DeferredUIEnter, once the `herdr` global exists)
	local REL ---@type string `<session>/<workspace>/<tab>/<pane>.sock`, from ROOT
	local DIR ---@type string the tab's directory
	local NAME ---@type string `<pane>.sock`
	local PATH ---@type string
	local TAB_LAST ---@type string
	local MAX_REQUEST = 4096 -- bytes, a request is one short line
	local TIMEOUT = 5000 -- ms for the client to send its request

	---@param state "serving"|"taken"|"error"
	---@param err? string
	local function set_state(state, err)
		vim.g.context_socket = { path = PATH or vim.NIL, root = ROOT, state = state, error = err }
	end

	---@param id string
	local function safe(id)
		return (id:gsub("[^%w%-_.]", "_"))
	end

	---@return boolean ok
	local function locate()
		local h = _G.herdr
		if not (h and h.workspace and h.tab) then
			return false
		end
		local parts = { safe(h.session), safe(h.workspace), safe(h.tab) }
		NAME = safe(h.pane) .. ".sock"
		REL = table.concat(parts, "/") .. "/" .. NAME
		DIR = ROOT .. "/" .. table.concat(parts, "/")
		PATH = DIR .. "/" .. NAME
		TAB_LAST = DIR .. "/last"
		return true
	end

	-- [[ queries ]] (on the main loop)

	---@param buf integer
	---@return string? path absolute, nil for a buffer without a file
	local function buf_path(buf)
		if vim.bo[buf].buftype ~= "" then
			return nil
		end
		local name = vim.api.nvim_buf_get_name(buf)
		return name ~= "" and vim.fs.normalize(name) or nil
	end

	---@param buf integer
	local function buf_info(buf)
		return {
			buf = buf,
			path = buf_path(buf) or vim.NIL,
			name = vim.api.nvim_buf_get_name(buf),
			buftype = vim.bo[buf].buftype,
			filetype = vim.bo[buf].filetype,
			modified = vim.bo[buf].modified,
			lines = vim.api.nvim_buf_line_count(buf),
		}
	end

	-- The loaded file buffer of `path` (relative to the cwd or absolute), symlinks resolved.
	---@param path string
	---@return integer? buf
	local function find_buf(path)
		local want = vim.fs.normalize(vim.fs.abspath(path))
		local real = uv.fs_realpath(want) or want
		for _, buf in ipairs(vim.api.nvim_list_bufs()) do
			local p = vim.api.nvim_buf_is_loaded(buf) and buf_path(buf)
			if p and (p == want or (uv.fs_realpath(p) or p) == real) then
				return buf
			end
		end
	end

	-- The window the user works in: the current one, or the previous one when the current is a
	-- float (a picker, a popup).
	---@return integer win
	local function work_win()
		local win = vim.api.nvim_get_current_win()
		if vim.api.nvim_win_get_config(win).relative ~= "" then
			local prev = vim.fn.win_getid(vim.fn.winnr("#"))
			if prev ~= 0 and vim.api.nvim_win_get_config(prev).relative == "" then
				return prev
			end
		end
		return win
	end

	-- The active visual selection, nil outside visual mode.
	local function selection()
		local mode = vim.api.nvim_get_mode().mode
		local kind = ({ v = "char", V = "line", ["\22"] = "block" })[mode:sub(1, 1)]
		if not kind then
			return nil
		end
		local a, b = vim.fn.getpos("v"), vim.fn.getpos(".")
		if a[2] > b[2] or (a[2] == b[2] and a[3] > b[3]) then
			a, b = b, a
		end
		return {
			mode = kind,
			start = { line = a[2], col = a[3] },
			["end"] = { line = b[2], col = b[3] },
		}
	end

	---@param _ table
	---@param reply fun(answer: table)
	local function context(_, reply)
		local win = work_win()
		local buf = vim.api.nvim_win_get_buf(win)
		local cursor = vim.api.nvim_win_get_cursor(win)
		local answer = {
			cwd = vim.fn.getcwd(),
			branch = vim.NIL,
			current = buf_info(buf),
			cursor = { line = cursor[1], col = cursor[2] + 1 },
			selection = win == vim.api.nvim_get_current_win() and selection() or vim.NIL,
			buffers = {},
		}
		for _, b in ipairs(vim.api.nvim_list_bufs()) do
			if vim.bo[b].buflisted then
				table.insert(answer.buffers, buf_info(b))
			end
		end
		local ok = pcall(
			vim.system,
			{ "git", "branch", "--show-current" },
			{ cwd = answer.cwd, text = true, timeout = 1000 },
			vim.schedule_wrap(function(out)
				local branch = out.code == 0 and vim.trim(out.stdout or "") or ""
				answer.branch = branch ~= "" and branch or vim.NIL
				reply(answer)
			end)
		)
		if not ok then -- no git
			reply(answer)
		end
	end

	local severities = { "error", "warn", "info", "hint" }

	---@param req table
	---@param reply fun(answer: table)
	local function diagnostics(req, reply)
		local bufnr
		if req.path ~= nil then
			if type(req.path) ~= "string" then
				return reply({ error = "path must be a string" })
			end
			bufnr = find_buf(req.path)
			if not bufnr then
				return reply({ diagnostics = {} })
			end
		end
		local list = {}
		for _, d in ipairs(vim.diagnostic.get(bufnr)) do
			if vim.api.nvim_buf_is_loaded(d.bufnr) then
				table.insert(list, {
					path = buf_path(d.bufnr) or vim.NIL,
					buf = d.bufnr,
					line = d.lnum + 1,
					col = d.col + 1,
					end_line = (d.end_lnum or d.lnum) + 1,
					end_col = (d.end_col or d.col) + 1,
					severity = severities[d.severity] or vim.NIL,
					source = d.source or vim.NIL,
					code = d.code ~= nil and tostring(d.code) or vim.NIL,
					message = d.message,
				})
			end
		end
		table.sort(list, function(x, y)
			if x.buf ~= y.buf then
				return x.buf < y.buf
			end
			return x.line < y.line or (x.line == y.line and x.col < y.col)
		end)
		reply({ diagnostics = list })
	end

	-- Only loaded buffers backed by a file: terminal, scratch and plugin buffers can hold secrets
	-- (and a file not loaded can be read from disk).
	---@param req table
	---@param reply fun(answer: table)
	local function buffer(req, reply)
		if type(req.path) ~= "string" or req.path == "" then
			return reply({ error = "path required" })
		end
		for _, k in ipairs({ "from", "to" }) do
			if req[k] ~= nil and (type(req[k]) ~= "number" or req[k] ~= math.floor(req[k])) then
				return reply({ error = k .. " must be an integer" })
			end
		end
		local buf = find_buf(req.path)
		if not buf then
			return reply({ error = "no loaded file buffer for " .. req.path })
		end
		local total = vim.api.nvim_buf_line_count(buf)
		local from = math.max(req.from or 1, 1)
		local to = math.min(req.to or total, total)
		local lines = from <= to and vim.api.nvim_buf_get_lines(buf, from - 1, to, false) or {}
		local info = buf_info(buf)
		info.from, info.to, info.content = from, math.max(to, from - 1), lines
		reply(info)
	end

	-- The directory a buffer is about: its file's, or the one an oil buffer lists.
	---@param buf integer
	---@return string?
	local function buf_dir(buf)
		local path = buf_path(buf)
		if path then
			return vim.fs.dirname(path)
		end
		if vim.bo[buf].filetype == "oil" then
			local ok, oil = pcall(require, "oil")
			local dir = ok and oil.get_current_dir(buf)
			return dir and vim.fs.normalize(dir) or nil
		end
	end

	-- Cheap (no git): asked on every herdr-popupx open.
	---@param _ table
	---@param reply fun(answer: table)
	local function dirs(_, reply)
		local win = work_win()
		reply({
			cwd = vim.fn.getcwd(win),
			buffer_dir = buf_dir(vim.api.nvim_win_get_buf(win)) or vim.NIL,
		})
	end

	local queries = { context = context, diagnostics = diagnostics, buffer = buffer, dirs = dirs }

	---@param line string
	---@param reply fun(answer: table)
	local function handle(line, reply)
		local ok, req = pcall(vim.json.decode, line)
		if not ok or type(req) ~= "table" then
			return reply({ error = "invalid json" })
		end
		local query = queries[req.q]
		if not query then
			return reply({ error = "unknown query" })
		end
		local ran, err = pcall(query, req, reply)
		if not ran then
			reply({ error = tostring(err) })
		end
	end

	-- [[ server ]] (pipe callbacks run outside the main loop: only `uv` there, the rest scheduled)

	local server ---@type uv.uv_pipe_t?

	---@param client uv.uv_pipe_t
	local function serve_client(client)
		local data = ""
		local done = false
		local timer = assert(uv.new_timer())
		local function close()
			if not timer:is_closing() then
				timer:close()
			end
			if not client:is_closing() then
				client:close()
			end
		end
		---@param answer table
		local function reply(answer)
			if done or client:is_closing() then
				return
			end
			done = true
			local ok, json = pcall(vim.json.encode, answer)
			if not ok then
				json = vim.json.encode({ error = "cannot encode the answer" })
			end
			local sent = client:write(json .. "\n", function(werr)
				if werr or not client:shutdown(close) then
					close()
				end
			end)
			if not sent then
				close()
			end
		end
		timer:start(TIMEOUT, 0, close)
		client:read_start(function(err, chunk)
			if err or not chunk then
				return close()
			end
			data = data .. chunk
			local nl = data:find("\n", 1, true)
			if not nl and #data <= MAX_REQUEST then
				return
			end
			client:read_stop()
			timer:stop()
			if not nl then
				return reply({ error = "request too long" })
			end
			local line = data:sub(1, nl - 1)
			vim.schedule(function()
				handle(line, reply)
			end)
		end)
	end

	-- `link` -> `target`, replaced atomically (symlink next to it, then rename).
	---@param link string
	---@param target string relative to the link's directory
	local function point(link, target)
		local tmp = ("%s/.%s.%d"):format(vim.fs.dirname(link), vim.fs.basename(link), uv.os_getpid())
		uv.fs_unlink(tmp)
		if uv.fs_symlink(target, tmp) and not uv.fs_rename(tmp, link) then
			uv.fs_unlink(tmp)
		end
	end

	-- The `last` links -> our socket: the neovim the user worked in last, in this tab (pi in a tab
	-- with several neovims) and anywhere (pi in a tab of its own).
	local function mark_last()
		if not server then
			return
		end
		point(TAB_LAST, NAME)
		point(ROOT_LAST, REL)
	end

	local function stop()
		if not server then
			return
		end
		server:close()
		server = nil
		uv.fs_unlink(PATH)
		if uv.fs_readlink(TAB_LAST) == NAME then
			uv.fs_unlink(TAB_LAST)
		end
		if uv.fs_readlink(ROOT_LAST) == REL then
			uv.fs_unlink(ROOT_LAST)
		end
		-- the tab / workspace / session dirs, once empty (rmdir fails on the others)
		local dir = DIR
		while dir ~= ROOT and uv.fs_rmdir(dir) do
			dir = vim.fs.dirname(dir)
		end
	end

	local function start()
		local pipe = assert(uv.new_pipe(false))
		local ok, err = pipe:bind(PATH)
		if ok then
			uv.fs_chmod(PATH, tonumber("600", 8))
			ok, err = pipe:listen(16, function(lerr)
				if lerr then
					return
				end
				local client = uv.new_pipe(false)
				if client and pipe:accept(client) then
					serve_client(client)
				elseif client then
					client:close()
				end
			end)
		end
		if not ok then
			pipe:close()
			if tostring(err):match("EADDRINUSE") then -- another instance won the race
				return set_state("taken")
			end
			set_state("error", tostring(err))
			return vim.notify("context socket: " .. tostring(err), vim.log.levels.WARN)
		end
		server = pipe
		set_state("serving")
		mark_last()
	end

	-- ROOT down to the tab's directory, each level 0700 (also when it already existed).
	---@return string? err
	local function make_dirs()
		local mode = tonumber("700", 8)
		local dir = ROOT
		for part in vim.gsplit(DIR:sub(#ROOT + 2), "/", { plain = true }) do
			uv.fs_mkdir(dir, mode)
			uv.fs_chmod(dir, mode)
			dir = dir .. "/" .. part
		end
		uv.fs_mkdir(dir, mode)
		uv.fs_chmod(dir, mode)
		local stat = uv.fs_stat(DIR)
		if not (stat and stat.type == "directory") then
			return "cannot create " .. DIR
		end
	end

	-- A socket that answers belongs to another neovim of this pane (one started in a :terminal of
	-- it): that one keeps it. One that refuses the connection was left by a crashed instance:
	-- removed, then ours is bound.
	local function probe()
		if not locate() then
			return set_state("error", "the `herdr` global gives no workspace / tab id")
		end
		local derr = make_dirs()
		if derr then
			set_state("error", derr)
			return vim.notify("context socket: " .. derr, vim.log.levels.WARN)
		end
		local stat = uv.fs_lstat(PATH)
		if stat and stat.type ~= "socket" then
			set_state("error", PATH .. " exists and is not a socket")
			return vim.notify("context socket: " .. PATH .. " is not a socket", vim.log.levels.WARN)
		end
		if not stat then
			return start()
		end
		local pipe = assert(uv.new_pipe(false))
		pipe:connect(PATH, function(err)
			pipe:close()
			vim.schedule(function()
				if not err then
					set_state("taken")
					return vim.notify(
						"context socket: served by another neovim of this herdr pane",
						vim.log.levels.INFO
					)
				end
				uv.fs_unlink(PATH)
				start()
			end)
		end)
	end

	local group = vim.api.nvim_create_augroup("context_socket", { clear = true })

	vim.api.nvim_create_autocmd("User", {
		group = group,
		pattern = "DeferredUIEnter",
		once = true,
		desc = "serve the context socket",
		callback = probe,
	})

	vim.api.nvim_create_autocmd("FocusGained", {
		group = group,
		desc = "point the context socket's `last` links at this neovim",
		callback = mark_last,
	})

	vim.api.nvim_create_autocmd("VimLeavePre", {
		group = group,
		desc = "remove the context socket",
		callback = stop,
	})
end
