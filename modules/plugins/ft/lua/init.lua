---@type vim.api.keyset.create_autocmd.callback_args
local args = ...

wk.add({
	{ "<leader>=", group = "dev", buffer = args.buf },
	{ "<leader>=s", "<cmd>source %<cr>", desc = "Source current file", buffer = args.buf },
})
