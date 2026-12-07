lze.load({
	"quicker",
	event = "DeferredUIEnter",
	after = function()
		require("quicker").setup()
	end,
})

wk.add({
	{
		"<M-q>",
		function()
			require("quicker").toggle()
		end,
		mode = "n",
		desc = "Toggle quickfix",
	},
})
