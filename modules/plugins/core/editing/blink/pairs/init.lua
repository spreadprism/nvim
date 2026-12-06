lze.load({
	"blink.pairs",
	event = "DeferredUIEnter",
	after = function()
		require("blink.pairs").setup({
			-- no rainbow pairs
			highlights = {
				enabled = false,
			},
		})
	end,
})
