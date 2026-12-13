-- Workspace tracker (./SKILL.md): the user commands the workspace file creates are deleted on
-- unload. A command it replaced is not put back.
---@param ws WorkspaceTracker
return function(ws)
	local api = vim.api

	ws.patch(api, "nvim_create_user_command", function(orig)
		return function(name, command, opts)
			if not ws.is_workspace() then
				return orig(name, command, opts)
			end
			if type(command) == "function" then
				command = ws.wrap(command)
			end
			orig(name, command, opts)
			ws.undo(function()
				pcall(api.nvim_del_user_command, name)
			end)
		end
	end)

	ws.patch(api, "nvim_buf_create_user_command", function(orig)
		return function(buf, name, command, opts)
			if not ws.is_workspace() then
				return orig(buf, name, command, opts)
			end
			if buf == 0 then
				buf = api.nvim_get_current_buf()
			end
			if type(command) == "function" then
				command = ws.wrap(command)
			end
			orig(buf, name, command, opts)
			ws.undo(function()
				pcall(api.nvim_buf_del_user_command, buf, name)
			end)
		end
	end)
end
