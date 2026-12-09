-- Workspace tracker (plugins/core/workspace): the `dap` global of a workspace file. It is
-- nvim-dap (loaded on first use of anything else), plus
--   dap.config("go", { { name = "server", program = workspace.root .. "/cmd/server" } })
-- the debug configurations of the workspace, removed when the file is unloaded. `type` is an
-- adapter of `dap.adapters` (./default.nix) or one of its aliases.
--
-- `dap.config` only stores: nothing loads dap. The configurations reach it through a
-- `dap.providers.configs` provider, and get their defaults when it asks for them: `request`,
-- `cwd` (the workspace root), then the enricher of their type (`workspace.dap.enrichers.<type>`,
-- a lua file returning `function(config, root)` -> a configuration or a list of them).
---@param ws WorkspaceTracker
return function(ws)
	local enricher_paths = nixInfo({}, "info", "workspace", "enrichers")
	-- `delve` -> `go`
	---@type table<string, string>
	local canonical = {}
	for name, adapter in pairs(nixInfo({}, "info", "dap", "adapters")) do
		for _, alias in ipairs(adapter.aliases or {}) do
			canonical[alias] = name
		end
	end

	---@class WorkspaceDapEntry
	---@field config dap.Configuration as given, with type / request / cwd
	---@field root string
	---@field enriched? dap.Configuration[]

	---@type WorkspaceDapEntry[]
	local entries = {}
	---@type table<string, fun(config: dap.Configuration, root: string): dap.Configuration|dap.Configuration[]>
	local enrichers = {}

	---@param entry WorkspaceDapEntry
	---@return dap.Configuration[]
	local function enrich(entry)
		if entry.enriched then
			return entry.enriched
		end
		local config = vim.deepcopy(entry.config)
		local adapter = canonical[config.type] or config.type
		local result = config
		if enricher_paths[adapter] then
			local ok, out = pcall(function()
				enrichers[adapter] = enrichers[adapter] or dofile(enricher_paths[adapter])
				return enrichers[adapter](config, entry.root)
			end)
			if ok then
				result = out
			else
				ws.notify(("dap.config %q: %s"):format(config.name or adapter, out), vim.log.levels.ERROR)
				result = {}
			end
		end
		entry.enriched = vim.islist(result) and result or { result }
		return entry.enriched
	end

	---@return dap.Configuration[]
	local function provider()
		local configs = {}
		for _, entry in ipairs(entries) do
			vim.list_extend(configs, enrich(entry))
		end
		return configs
	end

	local function install()
		require("dap").providers.configs.workspace = provider
	end
	if package.loaded.dap then
		install()
	else
		-- fired at the end of dap's setup (./init.lua)
		vim.api.nvim_create_autocmd("User", { pattern = "DapSetup", once = true, callback = install })
	end

	---@param adapter string adapter name or alias: the `type` of the configurations
	---@param configs dap.Configuration|dap.Configuration[]
	local function config(adapter, configs)
		vim.validate("type", adapter, "string")
		vim.validate("configs", configs, "table")
		if not vim.islist(configs) then
			configs = { configs }
		end
		local root = workspace.root or vim.fn.getcwd()
		---@type table<WorkspaceDapEntry, true>
		local added = {}
		for _, cfg in ipairs(configs) do
			---@type WorkspaceDapEntry
			local entry = {
				root = root,
				config = vim.tbl_deep_extend("force", { request = "launch", cwd = root }, cfg, { type = adapter }),
			}
			entries[#entries + 1] = entry
			added[entry] = true
		end
		ws.record(function()
			-- a session started from one of them loses its configuration
			if package.loaded.dap then
				local dap = require("dap")
				local session = dap.session()
				for entry in pairs(added) do
					for _, enriched in ipairs(entry.enriched or {}) do
						if session and session.config.name == enriched.name then
							pcall(dap.terminate)
							session = nil
						end
					end
				end
			end
			entries = vim.tbl_filter(function(entry)
				return not added[entry]
			end, entries)
		end)
	end

	ws.global(
		"dap",
		setmetatable({}, {
			__index = function(_, key)
				if key == "config" then
					return config
				end
				return require("dap")[key]
			end,
		})
	)
end
