-- Workspace tracker (plugins/core/workspace): the `lsp` global of a workspace file. It is
-- `vim.lsp`, except that `lsp.config` / `lsp.enable` are undone when the file is unloaded:
--   lsp.config("gopls", { root_dir = workspace.root })
-- The one place where `vim.lsp.config` is set at runtime (everything else is built by nix,
-- ./default.nix). The servers whose config changed are restarted once the (re)load is over.
-- `vim.lsp` is only loaded when the file uses `lsp`.
---@param ws WorkspaceTracker
return function(ws)
	-- servers whose config changed since the last restart
	---@type table<string, true>
	local dirty = {}

	-- `vim.lsp.config`'s own entry of a server (what was given to it, not the resolved config)
	---@param name string
	---@return vim.lsp.Config?
	local function raw(name)
		local configs = rawget(vim.lsp.config, "_configs")
		return configs and configs[name]
	end

	-- put an entry back as it was, nil included (`vim.lsp.config[name] = nil` is refused)
	---@param name string
	---@param config vim.lsp.Config?
	local function restore(name, config)
		local configs = rawget(vim.lsp.config, "_configs")
		if not configs then
			vim.lsp.config[name] = config or {}
			return
		end
		configs[name] = config
		-- as every write through `vim.lsp.config` does: forget the resolved config
		for server, enabled in pairs(vim.lsp._enabled_configs or {}) do
			if name == "*" or server == name then
				enabled.resolved_config = nil
			end
		end
	end

	---@param name string
	local function track(name)
		if not ws.is_workspace() then
			return
		end
		dirty[name] = true
		local previous = vim.deepcopy(raw(name))
		ws.undo(function()
			dirty[name] = true
			restore(name, previous)
		end)
	end

	local config = setmetatable({}, {
		__call = function(_, name, cfg)
			track(name)
			return vim.lsp.config(name, cfg)
		end,
		__index = function(_, name)
			return vim.lsp.config[name]
		end,
		__newindex = function(_, name, cfg)
			track(name)
			vim.lsp.config[name] = cfg
		end,
	})

	---@param name string|string[]
	---@param on? boolean
	local function enable(name, on)
		if ws.is_workspace() then
			for _, server in ipairs(type(name) == "table" and name or { name }) do
				local was = vim.lsp.is_enabled(server)
				if was ~= (on ~= false) then
					ws.undo(function()
						vim.lsp.enable(server, was)
					end)
				end
			end
		end
		return vim.lsp.enable(name, on)
	end

	ws.global(
		"lsp",
		setmetatable({}, {
			__index = function(_, key)
				if key == "config" then
					return config
				elseif key == "enable" then
					return enable
				end
				return vim.lsp[key]
			end,
		})
	)

	-- a running client keeps the config it was started with: restart those that changed
	ws.after_load(function()
		if next(dirty) == nil then
			return
		end
		local names = dirty
		dirty = {}
		local clients = vim.tbl_filter(function(client)
			return names["*"] or names[client.name]
		end, vim.lsp.get_clients())
		if #clients == 0 then
			return
		end
		for _, client in ipairs(clients) do
			client:stop(true)
		end
		-- `vim.lsp.enable` skips a buffer whose client is still shutting down: wait for them
		-- (2s at most), then re-run only the FileType autocmds it registered
		local attempts = 40
		local function reattach()
			if attempts > 0 then
				for _, client in ipairs(clients) do
					if not client:is_stopped() then
						attempts = attempts - 1
						vim.defer_fn(reattach, 50)
						return
					end
				end
			end
			pcall(vim.cmd.doautoall, "nvim.lsp.enable FileType")
		end
		vim.defer_fn(reattach, 10)
	end)
end
