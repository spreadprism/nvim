lze.load({
	"blink.pairs",
	-- only does something in insert mode
	event = "InsertEnter",
	after = function()
		require("blink.pairs").setup({
			-- no rainbow pairs
			highlights = {
				enabled = false,
			},
		})
	end,
})
