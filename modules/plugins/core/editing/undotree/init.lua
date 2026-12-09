-- Undo tree (jiaoshijie/undotree), loaded on the first `require("undotree")`: <M-u> toggles it,
-- on the right like the old config. In the tree: j / k move, <cr> undoes to the node, p
-- toggles the diff, q closes.
lze.load({
	"undotree",
	after = function()
		require("undotree").setup({
			position = "right",
		})
	end,
})

wk.add({
	{
		"<M-u>",
		function()
			require("undotree").toggle()
		end,
		mode = "n",
		desc = "Toggle undotree",
	},
})
