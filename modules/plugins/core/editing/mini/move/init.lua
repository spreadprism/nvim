-- defaults: <M-h/j/k/l> move the visual selection (visual) or the current line (normal)
lze.load({
	"mini.move",
	event = "DeferredUIEnter",
	after = function()
		require("mini.move").setup()
	end,
})
