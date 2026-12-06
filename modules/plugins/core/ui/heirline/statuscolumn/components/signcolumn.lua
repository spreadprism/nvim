-- the native sign column (`%s`), hidden with `signcolumn=no`
heirline.components.signcolumn = {
	condition = function()
		return vim.wo.signcolumn ~= "no"
	end,
	provider = "%s",
}
