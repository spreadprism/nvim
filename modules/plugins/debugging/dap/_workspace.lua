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
--
--   dap.adapter("go", { executable = { args = { "dap", "-l", "127.0.0.1:${port}", "--log" } } })
-- overrides an adapter while the workspace is loaded: a table is merged into it (into what a
-- function adapter resolves to), a function replaces it. Also the aliases of a nix adapter
-- (`go` -> `delve`). The adapter may be registered after the file ran (a plugin's, on
-- `DapSetup` or later): the overridden names leave `dap.adapters`' own keys for a metatable,
-- so whatever registers them later only changes the base the override applies to.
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

	-- [[ adapters ]]

	---@type table<string, { value: dap.Adapter|table }[]> overrides by adapter name, in call order
	local overrides = {}
	---@type table<string, any> the registered adapter of an overridden name
	local bases = {}

	-- `base` with the table overrides merged in; the last function override replaces it
	---@param name string
	local function resolve(name)
		local adapter = bases[name]
		for _, override in ipairs(overrides[name] or {}) do
			local value = override.value
			if type(value) == "function" or adapter == nil then
				adapter = value
			elseif type(adapter) == "table" then
				adapter = vim.tbl_deep_extend("force", adapter, value)
			else
				local inner = adapter
				adapter = function(cb, config, parent)
					inner(function(resolved)
						cb(vim.tbl_deep_extend("force", resolved, value))
					end, config, parent)
				end
			end
		end
		return adapter
	end

	-- an overridden name has no key of its own in `dap.adapters`: reads get `resolve`, writes
	-- (a plugin registering it) set its base
	local function proxy()
		local adapters = require("dap").adapters
		if getmetatable(adapters) then
			return adapters
		end
		return setmetatable(adapters, {
			__index = function(_, name)
				if overrides[name] then
					return resolve(name)
				end
			end,
			__newindex = function(tbl, name, value)
				if overrides[name] then
					bases[name] = value
				else
					rawset(tbl, name, value)
				end
			end,
		})
	end

	---@param name string
	local function take(name)
		local adapters = proxy()
		if not overrides[name] then
			bases[name] = rawget(adapters, name)
			rawset(adapters, name, nil)
			overrides[name] = {}
		end
	end

	---@param name string
	local function give_back(name)
		if overrides[name] and #overrides[name] == 0 then
			overrides[name] = nil
			if package.loaded.dap then
				rawset(require("dap").adapters, name, bases[name])
			end
			bases[name] = nil
		end
	end

	-- the overrides made before dap loaded: their names leave `dap.adapters` now
	local function install_adapters()
		local adapters = proxy()
		for name in pairs(overrides) do
			if rawget(adapters, name) ~= nil then
				bases[name] = rawget(adapters, name)
				rawset(adapters, name, nil)
			end
		end
	end

	---@param name string adapter name or alias
	---@param adapter dap.Adapter|table a table merged into the adapter, or a function replacing it
	local function adapter_override(name, adapter)
		vim.validate("name", name, "string")
		vim.validate("adapter", adapter, { "table", "function" })
		-- a nix adapter and its aliases are the same adapter
		local main = canonical[name] or name
		local names = { main }
		for alias, of in pairs(canonical) do
			if of == main then
				names[#names + 1] = alias
			end
		end
		local entry = { value = adapter }
		for _, n in ipairs(names) do
			if package.loaded.dap then
				take(n)
			else
				overrides[n] = overrides[n] or {}
			end
			table.insert(overrides[n], entry)
		end
		ws.undo(function()
			for _, n in ipairs(names) do
				for i, e in ipairs(overrides[n] or {}) do
					if e == entry then
						table.remove(overrides[n], i)
						break
					end
				end
				give_back(n)
			end
		end)
	end

	local function install()
		require("dap").providers.configs.workspace = provider
		install_adapters()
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
				elseif key == "adapter" then
					return adapter_override
				end
				return require("dap")[key]
			end,
		})
	)
end
