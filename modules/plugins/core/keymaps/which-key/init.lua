_G.wk = require("which-key")
wk.setup({
	win = {
		border = "rounded",
	},
	icons = {
		mappings = false,
	},
	-- no popup while an operator / visual block is pending
	defer = function(ctx)
		if vim.list_contains({ "d", "y", "v" }, ctx.operator) then
			return true
		end
		if vim.list_contains({ "<C-V>", "V" }, ctx.mode) then
			return true
		end
		return false
	end,
	plugins = {
		registers = false,
	},
})
