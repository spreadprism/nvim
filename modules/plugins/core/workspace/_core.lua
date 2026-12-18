-- Workspace core (./SKILL.md), loaded by ./init.lua the first time a workspace file has to be
-- run: never at startup without one.
--   journal      the undo function of every side effect the workspace file made, run in
--                reverse on unload
--   windows      the trackers' wrappers replace API functions only while workspace code runs:
--                the file itself, then the callbacks it defined
--   attribution  inside a window, a call is the workspace's when the nearest frame that is not
--                neovim's runtime, C or this code is the workspace file. Code the file merely
--                calls (a plugin, a required module) is not: its side effects are its own.
--   trackers     one lua file per kind of side effect (`workspace.trackers`, ./default.nix)
local host = ... ---@type { info: table, workspace: Workspace, is_trusted: fun(path: string): boolean }
local info, W = host.info, host.workspace
local levels = vim.log.levels

local M = {}

---@type fun()[]
local journal = {}
local depth = 0 -- open windows
local forced = 0 -- `ws.as_workspace` calls in progress
---@type string? chunk name (`@<path>`) of the loaded workspace file
local file_source

-- [[ attribution ]]
-- chunks that are neither the workspace file nor somebody else's code: this file, the trackers
---@type table<string, true>
local own = { [debug.getinfo(1, "S").source] = true }
local runtime = "@" .. (vim.env.VIMRUNTIME or "\0")

-- neovim's own lua (`vim.keymap.set` between the file and the API) and C functions
---@param source string
local function is_runtime(source)
	return source:sub(1, 1) ~= "@"
		or source:sub(1, 5) == "@vim/"
		or source:sub(1, #runtime) == runtime
		or source:find("/runtime/lua/vim/", 1, true) ~= nil
end

---@return boolean
local function attributed()
	if depth == 0 then
		return false
	end
	if forced > 0 then
		return true
	end
	local level = 2
	while true do
		local frame = debug.getinfo(level, "S")
		if not frame then
			-- only runtime / C between a window and here (e.g. a tail call left no frame)
			return true
		end
		local source = frame.source
		if source == file_source then
			return true
		end
		if not own[source] and not is_runtime(source) then
			return false
		end
		level = level + 1
	end
end

-- [[ windows ]]
---@class WorkspacePatch
---@field tbl table
---@field key any
---@field make fun(orig: any): any
---@field orig any
---@field wrapper any
---@field active? boolean

---@type WorkspacePatch[]
local patches = {}

local function open()
	depth = depth + 1
	if depth > 1 then
		return
	end
	for _, patch in ipairs(patches) do
		local current = patch.tbl[patch.key]
		if current ~= nil and current ~= patch.wrapper then
			-- built once, again only if somebody else replaced the function meanwhile
			if patch.wrapper == nil or current ~= patch.orig then
				patch.orig = current
				patch.wrapper = patch.make(current)
			end
			patch.tbl[patch.key] = patch.wrapper
			patch.active = true
		end
	end
end

local function close()
	depth = depth - 1
	if depth > 0 then
		return
	end
	for i = #patches, 1, -1 do
		local patch = patches[i]
		if patch.active and patch.tbl[patch.key] == patch.wrapper then
			patch.tbl[patch.key] = patch.orig
		end
		patch.active = false
	end
end

---@param ok boolean
local function leave(ok, ...)
	close()
	if not ok then
		error((...), 0)
	end
	return ...
end

---@param ok boolean
local function unforce(ok, ...)
	forced = forced - 1
	return leave(ok, ...)
end

-- [[ tracker API ]]
---@class WorkspaceTracker
local ws = {}

local before_file, after_file, after_load = {}, {}, {}

--- Replace `tbl[key]` by `make(original)` while a window is open.
---@param tbl table
---@param key any
---@param make fun(orig: any): any
function ws.patch(tbl, key, make)
	patches[#patches + 1] = { tbl = tbl, key = key, make = make }
end

--- Whether the code calling the tracker's wrapper is the workspace file.
---@return boolean
function ws.is_workspace()
	return attributed()
end

--- Add an undo function to the journal, whoever the caller is.
---@param fn fun()
function ws.undo(fn)
	journal[#journal + 1] = fn
end

--- Add an undo function to the journal if the caller is the workspace file.
---@param fn fun()
---@return boolean recorded
function ws.record(fn)
	if attributed() then
		journal[#journal + 1] = fn
		return true
	end
	return false
end

--- Wrap a callback the workspace file defined: a window is open while it runs.
---@generic F: function
---@param fn F
---@return F
function ws.wrap(fn)
	return function(...)
		open()
		return leave(pcall(fn, ...))
	end
end

--- Run `fn` as if it were the workspace file: what the trackers see inside is recorded.
---@param fn function
function ws.as_workspace(fn, ...)
	open()
	forced = forced + 1
	return unforce(pcall(fn, ...))
end

--- Hooks around the run of the workspace file, called with its path.
---@param before? fun(path: string)
---@param after? fun(path: string)
function ws.around_file(before, after)
	before_file[#before_file + 1] = before
	after_file[#after_file + 1] = after
end

--- Hook run once a (re)load is over: the old file is unloaded, the new one ran.
---@param fn fun()
function ws.after_load(fn)
	after_load[#after_load + 1] = fn
end

--- Expose a global to the workspace file (`lsp`, `dap`).
---@param name string
---@param value any
function ws.global(name, value)
	_G[name] = value
end

--- Expose a global table of overrides by filetype (`fmt`, `lint`): `<name>.<ft> = false | { ... }`
--- sets `overrides[ft]` (a copy), `nil` removes it; each assignment is undone on unload (the
--- previous value put back). The feature reads `overrides` when it runs.
---@param name string the global, also the prefix of the errors
---@param overrides table<string, false|string[]>
---@param what string what the list holds, for the errors ("formatter names")
function ws.ft_overrides(name, overrides, what)
	local proxy = setmetatable({}, {
		__index = function(_, ft)
			return overrides[ft]
		end,
		__newindex = function(_, ft, value)
			if type(ft) ~= "string" or ft == "" then
				error(("%s: the key is a filetype (or \"*\"), got %s"):format(name, vim.inspect(ft)), 2)
			end
			if value ~= nil and value ~= false then
				local ok = type(value) == "table" and (vim.islist(value) or next(value) == nil)
				if ok then
					for _, item in ipairs(value) do
						ok = ok and type(item) == "string"
					end
				end
				if not ok then
					error(
						("%s.%s: false or a list of %s, got %s"):format(name, ft, what, vim.inspect(value)),
						2
					)
				end
				value = vim.deepcopy(value)
			end
			local previous = overrides[ft]
			overrides[ft] = value
			ws.record(function()
				overrides[ft] = previous
			end)
		end,
	})
	ws.global(name, proxy)
end

---@param message string
---@param level? integer
function ws.notify(message, level)
	vim.notify(message, level or levels.INFO, { title = "Workspace" })
end

-- [[ loader ]]
---@param list function[]
local function call_all(list, ...)
	for _, fn in ipairs(list) do
		local ok, err = pcall(fn, ...)
		if not ok then
			ws.notify(tostring(err), levels.ERROR)
		end
	end
end

--- Run `content` as the workspace file `path`.
---@param path string
---@param content string
---@return boolean ok
function M.run(path, content)
	local chunk, err = loadstring(content, "@" .. path)
	if not chunk then
		ws.notify(tostring(err), levels.ERROR)
		return false
	end
	file_source = "@" .. path
	call_all(before_file, path)
	open()
	local ok, message = xpcall(chunk, debug.traceback)
	close()
	call_all(after_file, path)
	if not ok then
		-- what ran before the error stays in the journal: undone by the next unload
		ws.notify(tostring(message), levels.ERROR)
	end
	return ok
end

--- Run the workspace file if it is trusted (`:h trust`). An untrusted one is not run, without a
--- prompt: the state (statusline) says so, `:trust` / `:WorkspaceTrust` runs it.
---@param path string
---@param on_run? fun() called once the file is known to be trusted, right before it runs
---@return "untrusted"|"failed"|"loaded"
function M.load(path, on_run)
	if not host.is_trusted(path) then
		return "untrusted"
	end
	local file = io.open(path, "rb")
	local content = file and file:read("*a")
	if file then
		file:close()
	end
	if type(content) ~= "string" then
		return "untrusted"
	end
	if on_run then
		on_run()
	end
	return M.run(path, content) and "loaded" or "failed"
end

--- Undo everything the workspace file did, last side effect first.
function M.unload()
	local undos = journal
	journal = {}
	file_source = nil
	for i = #undos, 1, -1 do
		local ok, err = pcall(undos[i])
		if not ok then
			ws.notify("undo failed: " .. tostring(err), levels.WARN)
		end
	end
end

--- End of a (re)load, with or without a new file.
function M.finish()
	call_all(after_load)
end

--- Run a scratch workspace file with its own journal, call `inside`, then unload it: the
--- loaded workspace is left as it was (`:checkhealth workspace`).
---@param path string
---@param content string
---@param inside fun()
function M.sandbox(path, content, inside)
	local saved = { journal = journal, source = file_source, root = W.root, file = W.file }
	journal = {}
	W.file, W.root = path, vim.fs.dirname(path)
	local ok, err = pcall(function()
		M.run(path, content)
		inside()
	end)
	M.unload()
	journal, file_source = saved.journal, saved.source
	W.root, W.file = saved.root, saved.file
	if not ok then
		error(err, 0)
	end
end

-- [[ trackers ]]
---@type string[]
local trackers = {}
for _, tracker in ipairs(info.trackers or {}) do
	own["@" .. tracker.path] = true
	local ok, err = pcall(function()
		assert(loadfile(tracker.path))()(ws)
	end)
	if ok then
		trackers[#trackers + 1] = tracker.name
	else
		ws.notify(("tracker %s: %s"):format(tracker.name, err), levels.ERROR)
	end
end

---@return { entries: integer, trackers: string[] }
function M.status()
	return { entries = #journal, trackers = trackers }
end

return M
