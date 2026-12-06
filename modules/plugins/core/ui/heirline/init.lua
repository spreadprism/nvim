lze.load({
	"heirline",
	for_cat = "heirline",
	event = "UIEnter",
	before = function()
		-- one global statusline instead of one per window
		vim.o.laststatus = 3
	end,
	after = function()
		-- a bar no file set stays nil, so heirline leaves that option alone
		---@diagnostic disable-next-line: param-type-mismatch
		require("heirline").setup(heirline.bars)
	end,
})
