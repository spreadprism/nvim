-- nvim-dap adapter for go (delve). Attaches to a running `dlv` for a remote attach
-- configuration, otherwise starts `dlv dap` on a free port.
---@param callback fun(adapter: dap.Adapter)
---@param config dap.Configuration
return function(callback, config)
	---@type dap.ServerAdapter
	local adapter = {
		type = "server",
	}

	if config.mode == "remote" and config.request == "attach" then
		adapter.host = config.host or "127.0.0.1"
		adapter.port = config.port or "38697"
	else
		adapter.port = "${port}"
		adapter.executable = {
			command = "dlv",
			args = { "dap", "-l", "127.0.0.1:${port}", "--log", "--log-output=dap" },
			detached = vim.fn.has("win32") == 0,
		}
	end
	callback(adapter)
end
