-- Undo tree: neovim's built-in one (`:h undotree`), loaded on first use. `open` toggles: a
-- second <M-u> (from the buffer or from the tree) closes it. Moving in the tree undoes.
wk.add({
	{
		"<M-u>",
		function()
			vim.cmd.packadd("nvim.undotree")
			-- on the right, like the old plugin's `position = "right"`
			require("undotree").open({ command = "botright 30vnew" })
		end,
		mode = "n",
		desc = "Toggle undotree",
	},
})
