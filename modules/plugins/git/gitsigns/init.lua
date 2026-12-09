-- Gitsigns: hunk signs + highlighted line numbers, <M-b> toggles the current line blame
-- (buffer-local, only in buffers gitsigns attached to).
lze.load({
	"gitsigns",
	cmd = "Gitsigns",
	event = "DeferredUIEnter",
	after = function()
		require("gitsigns").setup({
			signcolumn = true,
			numhl = true,
			current_line_blame_opts = {
				delay = 10,
			},
			current_line_blame_formatter = "<author>, <author_time:%R>",
			preview_config = {
				border = "rounded",
			},
			on_attach = function(bufnr)
				wk.add({
					{
						"<M-b>",
						"<cmd>Gitsigns toggle_current_line_blame<cr>",
						mode = "n",
						buffer = bufnr,
						desc = "Toggle line blame",
					},
				})
			end,
		})
	end,
})
