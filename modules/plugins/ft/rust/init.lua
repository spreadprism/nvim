---@type vim.api.keyset.create_autocmd.callback_args
local args = ...

wk.add({
	{ "<localleader>c", "<cmd>RustLsp openCargo<cr>", desc = "Open Cargo.toml", buffer = args.buf },
})
