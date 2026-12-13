-- Workspace tracker (./SKILL.md): the keymaps the workspace file sets are deleted on unload,
-- and the mapping each one replaced is put back. `vim.keymap.set` ends in one of the two API
-- functions patched here, so it is covered (as are the keymaps which-key creates for `wk.add`,
-- plugins/core/keymaps/which-key).
---@param ws WorkspaceTracker
return function(ws)
	local api = vim.api

	-- the mappings of `mode` by raw lhs; nil for a mode that can't be listed (abbreviations)
	---@param get fun(mode: string): table[]
	---@param mode string
	---@return table<string, table>?
	local function list(get, mode)
		local ok, maps = pcall(get, mode)
		if not ok then
			return nil
		end
		local by_lhs = {}
		for _, map in ipairs(maps) do
			by_lhs[map.lhsraw] = map
		end
		return by_lhs
	end

	---@param a table
	---@param b table
	local function same(a, b)
		return a.rhs == b.rhs and a.callback == b.callback and a.expr == b.expr and a.noremap == b.noremap
	end

	---@param set fun(mode: string, lhs: string, rhs: string, opts: table?)
	---@param get fun(mode: string): table[]
	---@param del fun(mode: string, lhs: string)
	---@param mode string
	---@param lhs string
	---@param rhs string
	---@param opts? table
	local function track(set, get, del, mode, lhs, rhs, opts)
		if type(opts) == "table" and type(opts.callback) == "function" then
			opts = vim.tbl_extend("force", {}, opts)
			opts.callback = ws.wrap(opts.callback)
		end
		local before = list(get, mode)
		set(mode, lhs, rhs, opts)
		local after = before and list(get, mode)
		local previous ---@type table? the mapping this one replaced
		if before and after then
			local created = false
			for raw, map in pairs(after) do
				local old = before[raw]
				if not old or not same(old, map) then
					previous, created = old, true
					break
				end
			end
			if not created then
				return -- the same mapping was already there: nothing to undo
			end
		end
		ws.undo(function()
			pcall(del, mode, lhs)
			if previous then
				pcall(set, mode, previous.lhs, previous.rhs or "", {
					callback = previous.callback,
					desc = previous.desc,
					noremap = previous.noremap == 1,
					silent = previous.silent == 1,
					expr = previous.expr == 1,
					nowait = previous.nowait == 1,
					script = previous.script == 1,
					replace_keycodes = previous.expr == 1 and previous.replace_keycodes == 1 or nil,
				})
			end
		end)
	end

	ws.patch(api, "nvim_set_keymap", function(orig)
		return function(mode, lhs, rhs, opts)
			if not ws.is_workspace() then
				return orig(mode, lhs, rhs, opts)
			end
			return track(orig, function(m)
				return api.nvim_get_keymap(m)
			end, function(m, l)
				return api.nvim_del_keymap(m, l)
			end, mode, lhs, rhs, opts)
		end
	end)

	ws.patch(api, "nvim_buf_set_keymap", function(orig)
		return function(buf, mode, lhs, rhs, opts)
			if not ws.is_workspace() then
				return orig(buf, mode, lhs, rhs, opts)
			end
			if buf == 0 then
				buf = api.nvim_get_current_buf()
			end
			return track(function(m, l, r, o)
				return orig(buf, m, l, r, o)
			end, function(m)
				return api.nvim_buf_get_keymap(buf, m)
			end, function(m, l)
				return api.nvim_buf_del_keymap(buf, m, l)
			end, mode, lhs, rhs, opts)
		end
	end)
end
