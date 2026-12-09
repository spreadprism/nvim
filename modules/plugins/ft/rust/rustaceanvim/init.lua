-- Read by rustaceanvim's ftplugin on the first rust buffer.
---@type rustaceanvim.Opts
vim.g.rustaceanvim = {
	tools = {
		-- `:RustLsp testables` / runnables tests through neotest (plugins/testing/neotest)
		test_executor = "neotest",
		-- no `cargo clippy` on save by rust-analyzer: nvim-lint runs clippy (..)
		enable_clippy = false,
	},
	dap = {
		-- codelldb (on PATH, ./default.nix), started on a free port
		adapter = function()
			---@type dap.Adapter
			---@diagnostic disable-next-line: return-type-mismatch
			return {
				type = "server",
				host = "127.0.0.1",
				port = "${port}",
				executable = {
					command = "codelldb",
					args = { "--port", "${port}" },
				},
				enrich_config = function(config, on_config)
					config.console = "internalConsole"
					on_config(config)
				end,
			}
		end,
		-- no debug configurations generated from the cargo targets on attach
		autoload_configurations = false,
	},
}
