-- Workspace tracker (./SKILL.md): the autocmds and augroups the workspace file creates are
-- deleted on unload. Their callbacks, and the functions the file schedules, run in a window:
-- what they create in turn is recorded too.
---@param ws WorkspaceTracker
return function(ws)
	local api = vim.api

	ws.patch(api, "nvim_create_autocmd", function(orig)
		return function(event, opts)
			if not ws.is_workspace() then
				return orig(event, opts)
			end
			if type(opts) == "table" and type(opts.callback) == "function" then
				opts = vim.tbl_extend("force", {}, opts)
				opts.callback = ws.wrap(opts.callback)
			end
			local id = orig(event, opts)
			ws.undo(function()
				pcall(api.nvim_del_autocmd, id)
			end)
			return id
		end
	end)

	ws.patch(api, "nvim_create_augroup", function(orig)
		return function(name, opts)
			if not ws.is_workspace() then
				return orig(name, opts)
			end
			-- a group that was already there is somebody else's: kept
			local existed = pcall(api.nvim_get_autocmds, { group = name })
			local id = orig(name, opts)
			if not existed then
				ws.undo(function()
					pcall(api.nvim_del_augroup_by_id, id)
				end)
			end
			return id
		end
	end)

	ws.patch(vim, "schedule", function(orig)
		return function(fn)
			if type(fn) == "function" and ws.is_workspace() then
				fn = ws.wrap(fn)
			end
			return orig(fn)
		end
	end)

	ws.patch(vim, "defer_fn", function(orig)
		return function(fn, timeout)
			if type(fn) == "function" and ws.is_workspace() then
				fn = ws.wrap(fn)
			end
			return orig(fn, timeout)
		end
	end)
end
