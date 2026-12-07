-- Formatting. The formatters and their filetypes come from nix (`format.formatters`, ./default.nix).
lze.load({
	"conform",
	-- the first write loads it; lze re-fires BufWritePre for conform's new `Conform` group, so
	-- that write is formatted too
	event = "BufWritePre",
	cmd = "ConformInfo",
	after = function()
		local format = nixInfo({}, "info", "format")
		require("conform").setup({
			formatters_by_ft = format.by_ft or {},
			formatters = format.formatters or {},
			-- conform's BufWritePre autocmd; never falls back to the LSP formatter
			format_on_save = { timeout_ms = 1000 },
		})
	end,
})
