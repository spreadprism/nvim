-- Context lines of the scopes above the window's first line, at most 3 (the innermost kept).
lze.load({
	"treesitter-context",
	event = "DeferredUIEnter",
	after = function()
		require("treesitter-context").setup({
			mode = "topline",
			max_lines = 3,
			trim_scope = "inner",
			-- returning false disables it in the buffer
			on_attach = function(buf)
				if vim.b[buf].ts_context_disable then
					return false
				end
				return not vim.tbl_contains({
					"pi-chat-history",
					"pi-chat-prompt",
					"crust_input",
					"crust_output",
				}, vim.bo[buf].filetype)
			end,
		})
	end,
})
