-- Workspace tracker (./SKILL.md): global options and `vim.g` variables the workspace file sets
-- get their previous value back on unload.
--
-- Options are compared before / after the file runs instead of being intercepted: they are set
-- through too many paths (`vim.o`, `vim.opt`, `:set`, the API) and OptionSet does not fire at
-- startup. So an option set later, from a callback, is not undone.
-- A value local to the current buffer / window is undone only when the global one changed with
-- it (`vim.o.x`, `:set`); set alone (`vim.bo.x`, `:setlocal`) it is left and reported: buffer /
-- window-local options are not tracked.
---@param ws WorkspaceTracker
return function(ws)
	local api = vim.api

	---@type table<string, "global"|"buf"|"win">?
	local scopes
	-- change on their own while a file runs
	local ignored = { modified = true }
	---@type table<string, true>
	local warned = {}

	---@class WorkspaceOptions
	---@field global table<string, any>
	---@field buf table<string, any>
	---@field win table<string, any>
	---@field bufnr integer
	---@field winid integer

	---@return WorkspaceOptions
	local function snapshot()
		if not scopes then
			scopes = {}
			for name, option in pairs(api.nvim_get_all_options_info()) do
				if not ignored[name] then
					scopes[name] = option.scope
				end
			end
		end
		local get = api.nvim_get_option_value
		---@type WorkspaceOptions
		local values = {
			global = {},
			buf = {},
			win = {},
			bufnr = api.nvim_get_current_buf(),
			winid = api.nvim_get_current_win(),
		}
		for name, scope in pairs(scopes) do
			local ok, value = pcall(get, name, { scope = "global" })
			if ok then
				values.global[name] = value
			end
			if scope == "buf" or scope == "win" then
				ok, value = pcall(get, name, { [scope] = 0 })
				if ok then
					values[scope][name] = value
				end
			end
		end
		return values
	end

	---@type WorkspaceOptions?
	local before

	ws.around_file(function()
		before = snapshot()
	end, function(path)
		if not before then
			return
		end
		local old, new = before, snapshot()
		before = nil
		for name, value in pairs(old.global) do
			if new.global[name] ~= nil and new.global[name] ~= value then
				ws.undo(function()
					pcall(api.nvim_set_option_value, name, value, { scope = "global" })
				end)
			end
		end
		for scope, id in pairs({ buf = new.bufnr, win = new.winid }) do
			-- same buffer / window as before the file, else the values are not comparable
			if id == (scope == "buf" and old.bufnr or old.winid) then
				for name, value in pairs(old[scope]) do
					if new[scope][name] ~= nil and new[scope][name] ~= value then
						if new.global[name] ~= old.global[name] then
							ws.undo(function()
								pcall(api.nvim_set_option_value, name, value, { [scope] = id })
							end)
						elseif not warned[name] then
							warned[name] = true
							ws.notify(
								("%s: the %s-local option `%s` is not undone on reload"):format(
									vim.fn.fnamemodify(path, ":~"),
									scope == "buf" and "buffer" or "window",
									name
								),
								vim.log.levels.WARN
							)
						end
					end
				end
			end
		end
	end)

	-- `vim.g.x = v`: the previous value (nil: the variable is removed again)
	ws.patch(vim, "g", function(orig)
		return setmetatable({}, {
			__index = function(_, key)
				return orig[key]
			end,
			__newindex = function(_, key, value)
				if ws.is_workspace() then
					local previous = orig[key]
					ws.undo(function()
						orig[key] = previous
					end)
				end
				orig[key] = value
			end,
		})
	end)
end
