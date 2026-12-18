-- `:checkhealth workspace` (plugins/core/workspace): the state of the workspace, then a
-- self-test. A scratch workspace file runs in a sandbox (its own journal, the loaded workspace
-- is left alone), every tracker is checked, the file is unloaded, and everything must be back
-- as it was. It loads what it tests: the core, `vim.lsp`, and dap / which-key when installed.
local M = {}

local PATH = "/workspace-selftest/.nvim.lua"

local SCRATCH = [[
local group = vim.api.nvim_create_augroup("ws_selftest", {})
vim.api.nvim_create_autocmd("User", {
	group = group,
	pattern = "WsSelftest",
	callback = function()
		vim.keymap.set("n", "<Plug>(ws-callback)", "callback")
	end,
})
vim.keymap.set("n", "<Plug>(ws-new)", function() end)
vim.keymap.set("n", "<Plug>(ws-old)", "new")
vim.api.nvim_create_user_command("WsSelftest", function() end, {})
vim.o.makeprg = "ws-selftest"
vim.g.ws_selftest = 1
pcall(function()
	vim.g.ws_selftest_pcall = 1
end)
vim.schedule(function()
	vim.g.ws_selftest_scheduled = 1
end)
lsp.config("ws_selftest", { cmd = { "true" } })
dap.config("ws_selftest", { name = "selftest" })
dap.adapter("ws_selftest", { command = "override" })
wk.add({ { "<Plug>(ws-wk)", "wk", desc = "selftest" } })
if db then
	db.connection("postgres", { name = "ws_selftest", username = "u", password = "p" })
end
if fmt then
	fmt.ws_selftest = { "trim_whitespace" }
	fmt.ws_selftest_off = false
	fmt.ws_selftest_off = { "twice" }
end
if lint then
	lint.ws_selftest = { "selftest" }
	lint.ws_selftest_off = false
	lint.ws_selftest_off = { "twice" }
end
__ws_foreign()
]]

---@param lhs string
---@return string? rhs nil when not mapped ("" for a lua callback)
local function mapped(lhs)
	local map = vim.fn.maparg(lhs, "n", false, true)
	if next(map) == nil then
		return nil
	end
	return map.rhs or ""
end

---@param name string
local function has_group(name)
	return (pcall(vim.api.nvim_get_autocmds, { group = name }))
end

---@return boolean? nil when the database workbench is not installed
local function has_db_connection()
	local registry = package.loaded["workspace-db"]
	if not registry then
		return nil
	end
	for _, entry in ipairs(registry.entries) do
		if entry.name == "ws_selftest" then
			return entry.url == "postgres://ws_selftest" and entry.params.username == "u"
		end
	end
	return false
end

--- The overrides the scratch file sets through `fmt` / `lint` (`ws.ft_overrides`).
---@param module string the registry: "workspace-format", "workspace-lint"
---@param first string the value of `ws_selftest`
---@return boolean? nil when the feature (conform, nvim-lint) is not installed
local function has_ft_overrides(module, first)
	local registry = package.loaded[module]
	if not registry then
		return nil
	end
	local o = registry.overrides
	return vim.deep_equal(o.ws_selftest, { first }) and vim.deep_equal(o.ws_selftest_off, { "twice" })
end

---@param module string
---@return boolean? nil when not installed
local function ft_overrides_gone(module)
	local registry = package.loaded[module]
	if not registry then
		return nil
	end
	return registry.overrides.ws_selftest == nil and registry.overrides.ws_selftest_off == nil
end

---@return boolean? nil when dap is not installed
local function has_dap_config()
	if not nixInfo(false, "settings", "cats", "dap") then
		return nil
	end
	local provider = require("dap").providers.configs.workspace
	for _, config in ipairs(provider and provider(0) or {}) do
		if config.name == "selftest" and config.type == "ws_selftest" then
			return config.request == "launch" and config.cwd == vim.fs.dirname(PATH)
		end
	end
	return false
end

---@return boolean? nil when which-key is not installed, or not started (headless: it starts on
--- VimEnter, after a `+checkhealth`)
local function has_wk_entry()
	if not nixInfo(false, "settings", "cats", "which-key") then
		return nil
	end
	-- sets which-key up (lze); it applies the `wk.add`s on the next tick
	require("which-key")
	local Config = require("which-key.config")
	vim.wait(500, function()
		return Config.loaded == true
	end)
	if not Config.loaded then
		return nil
	end
	-- the workspace's spec comes right after
	vim.wait(100)
	for _, mapping in ipairs(Config.mappings) do
		if mapping.desc == "selftest" then
			return true
		end
	end
	return false
end

function M.check()
	local health = vim.health
	health.start("workspace")
	if type(_G.workspace) ~= "table" then
		health.error("the `workspace` global is missing (plugins/core/workspace/init.lua)")
		return
	end
	if workspace.file then
		health.ok(("%s (%s)"):format(workspace.file, workspace.state))
	else
		health.info("no `.nvim.lua` loaded")
	end
	local core = workspace.core()
	local status = core.status()
	health.info("trackers: " .. table.concat(status.trackers, ", "))
	health.info(("recorded side effects: %d"):format(status.entries))

	health.start("workspace: self-test")
	---@param what string
	---@param ok boolean?
	local function check(what, ok)
		if ok == nil then
			health.info(what .. ": not installed or not started, skipped")
		elseif ok then
			health.ok(what)
		else
			health.error(what)
		end
	end

	-- what the scratch file must leave alone or put back
	vim.keymap.set("n", "<Plug>(ws-old)", "old")
	-- an adapter the file overrides (`dap.adapter`), registered again while it is loaded
	local adapters = nixInfo(false, "settings", "cats", "dap") and require("dap").adapters or nil
	if adapters then
		adapters.ws_selftest = { type = "executable", command = "base", args = { "a" } }
	end
	local makeprg = vim.o.makeprg
	-- code the file calls that is not the file: its side effects are not the workspace's
	_G.__ws_foreign =
		assert(loadstring('vim.keymap.set("n", "<Plug>(ws-foreign)", "foreign")', "@/workspace-selftest/foreign.lua"))

	-- what gets notified meanwhile (a failing hook, a tracker error) belongs in the report
	local notify, messages = vim.notify, {}
	---@diagnostic disable-next-line: duplicate-set-field
	vim.notify = function(message)
		messages[#messages + 1] = tostring(message)
	end

	local ok, err = pcall(core.sandbox, PATH, SCRATCH, function()
		check("autocmd + augroup created", has_group("ws_selftest"))
		check("keymap created", mapped("<Plug>(ws-new)") ~= nil)
		check("keymap replaced", mapped("<Plug>(ws-old)") == "new")
		check("user command created", vim.fn.exists(":WsSelftest") == 2)
		check("option set", vim.o.makeprg == "ws-selftest")
		check("vim.g set (also under pcall)", vim.g.ws_selftest == 1 and vim.g.ws_selftest_pcall == 1)
		vim.api.nvim_exec_autocmds("User", { pattern = "WsSelftest" })
		check("keymap created by an autocmd callback", mapped("<Plug>(ws-callback)") == "callback")
		check(
			"scheduled function ran",
			vim.wait(1000, function()
				return vim.g.ws_selftest_scheduled == 1
			end)
		)
		check("lsp.config set", vim.lsp.config.ws_selftest ~= nil)
		check("dap.config: configuration with its defaults", has_dap_config())
		if adapters then
			local merged = adapters.ws_selftest
			adapters.ws_selftest = { type = "executable", command = "late", args = { "b" } }
			local late = adapters.ws_selftest
			check(
				"dap.adapter: merged into the adapter, also one registered later",
				merged.command == "override"
					and merged.args[1] == "a"
					and late.command == "override"
					and late.args[1] == "b"
			)
		else
			check("dap.adapter: merged into the adapter, also one registered later", nil)
		end
		check("db.connection: workspace connection stored", has_db_connection())
		check("fmt: overrides stored", has_ft_overrides("workspace-format", "trim_whitespace"))
		check("lint: overrides stored", has_ft_overrides("workspace-lint", "selftest"))
		local wk_entry = has_wk_entry()
		check("wk.add: registered in which-key, keymap created", wk_entry and mapped("<Plug>(ws-wk)") == "wk")
	end)
	if not ok then
		health.error("self-test failed: " .. tostring(err))
	end

	check("unload: autocmd + augroup deleted", not has_group("ws_selftest"))
	check("unload: keymaps deleted", mapped("<Plug>(ws-new)") == nil and mapped("<Plug>(ws-callback)") == nil)
	check("unload: replaced keymap put back", mapped("<Plug>(ws-old)") == "old")
	check("unload: user command deleted", vim.fn.exists(":WsSelftest") == 0)
	check("unload: option restored", vim.o.makeprg == makeprg)
	check(
		"unload: vim.g restored",
		vim.g.ws_selftest == nil and vim.g.ws_selftest_pcall == nil and vim.g.ws_selftest_scheduled == nil
	)
	check("unload: lsp.config restored", rawget(vim.lsp.config, "_configs").ws_selftest == nil)
	---@param present boolean? nil: not installed
	local function gone(present)
		if present == nil then
			return nil
		end
		return not present
	end
	check("unload: dap configuration removed", gone(has_dap_config()))
	check("unload: db connection removed", gone(has_db_connection()))
	check("unload: fmt overrides removed", ft_overrides_gone("workspace-format"))
	check("unload: lint overrides removed", ft_overrides_gone("workspace-lint"))
	if adapters then
		check("unload: dap adapter put back (the last registered)", rawget(adapters, "ws_selftest").command == "late")
		adapters.ws_selftest = nil
	else
		check("unload: dap adapter put back (the last registered)", nil)
	end
	local wk_entry = has_wk_entry()
	if wk_entry ~= nil then
		wk_entry = wk_entry or mapped("<Plug>(ws-wk)") ~= nil
	end
	check("unload: wk.add undone", gone(wk_entry))
	check("code called by the file is not the workspace's", mapped("<Plug>(ws-foreign)") == "foreign")

	vim.wait(100)
	vim.notify = notify
	for _, message in ipairs(messages) do
		health.warn("notified during the self-test: " .. message)
	end

	pcall(vim.keymap.del, "n", "<Plug>(ws-old)")
	pcall(vim.keymap.del, "n", "<Plug>(ws-foreign)")
	_G.__ws_foreign = nil
end

return M
