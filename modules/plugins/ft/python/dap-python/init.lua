-- Python debug adapter, set up once dap is loaded. Only the adapter: no default configurations
-- (`include_configs = false`), the debug configurations are the project's. Without an active
-- `VIRTUAL_ENV` / `CONDA_PREFIX`, the debuggee runs on venv-selector's interpreter.
lze.load({
	"dap-python",
	after = function()
		local dap_python = require("dap-python")
		dap_python.setup("uv", { include_configs = false })
		dap_python.resolve_python = function()
			return require("venv-selector").python()
		end
	end,
})

vim.api.nvim_create_autocmd("User", {
	pattern = "DapSetup",
	once = true,
	callback = function()
		lze.trigger_load("dap-python")
	end,
})
