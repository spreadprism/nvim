-- Tests. The adapters and their options come from nix (`neotest.adapters`, ./default.nix).
local info = nixInfo({}, "info", "neotest")

-- the adapter plugins: registered only, loaded by the `require`s below
local libs = {}
for _, name in ipairs(info.plugins or {}) do
	libs[#libs + 1] = { name }
end
lze.load(libs)

--- The adapters declared in nix. A callable module (function, or table with `__call`: most
--- adapters) is called with its `config`; a plain table is the adapter itself.
---@return neotest.Adapter[]
local function adapters()
	local list = {}
	for _, spec in ipairs(info.adapters or {}) do
		local ok, adapter = pcall(require, spec.module)
		if ok then
			local mt = getmetatable(adapter)
			if type(adapter) == "function" or (mt and mt.__call) then
				adapter = adapter(spec.config or {})
			end
			list[#list + 1] = adapter
		else
			vim.notify(("neotest: adapter %s: %s"):format(spec.module, adapter), vim.log.levels.WARN)
		end
	end
	return list
end

lze.load({
	"neotest",
	cmd = "Neotest",
	after = function()
		-- overseer's neotest consumer (shipped by overseer): tests run as overseer tasks
		local consumers = {}
		if nixInfo(false, "settings", "cats", "overseer") then
			lze.trigger_load("overseer")
			consumers.overseer = require("neotest.consumers.overseer")
		end
		require("neotest").setup({
			adapters = adapters(),
			consumers = consumers,
			-- no scan of the whole project for tests: a file's tests are found when it is opened
			discovery = {
				enabled = false,
			},
			summary = {
				mappings = {
					expand = { "<tab>" },
					jumpto = "<CR>",
				},
			},
		})
	end,
})

wk.add({
	{
		"<leader>dt",
		function()
			require("neotest").run.run({ strategy = "dap" })
		end,
		mode = "n",
		desc = "Debug nearest test",
	},
	{ "<leader>u", group = "unit-testing" },
	{ "<leader>ue", "<cmd>Neotest summary<cr>", mode = "n", desc = "Tests explorer" },
	{
		"<leader>uc",
		function()
			require("neotest").run.run()
		end,
		mode = "n",
		desc = "Test current function",
	},
	{
		"<leader>uf",
		function()
			require("neotest").run.run(vim.fn.expand("%"))
		end,
		mode = "n",
		desc = "Test current file",
	},
	{
		"<leader>up",
		function()
			require("neotest").run.run(vim.fn.getcwd())
		end,
		mode = "n",
		desc = "Test current project",
	},
	{
		"<leader>ux",
		function()
			require("neotest").run.stop()
		end,
		mode = "n",
		desc = "Stop current test",
	},
})
