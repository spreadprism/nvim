-- Annotate the function / class / type under the cursor (docstring, LuaLS / JSDoc / godoc ...),
-- its placeholders jumpable as a luasnip snippet.
lze.load({
	"neogen",
	after = function()
		require("neogen").setup({
			snippet_engine = "luasnip",
		})
	end,
})

wk.add({
	{
		"gca",
		function()
			require("neogen").generate()
		end,
		mode = "n",
		desc = "Annotate",
	},
})
