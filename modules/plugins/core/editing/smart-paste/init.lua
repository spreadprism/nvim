-- Wraps p / P / gp / gP (normal and visual); the mappings are the plugin's own, with
-- descriptions. Not its `]p` / `[p` (charwise paste on a new line): those are the next /
-- previous parameter moves (plugins/core/treesitter/textobjects).
lze.load({
	"smart-paste",
	event = "DeferredUIEnter",
	after = function()
		require("smart-paste").setup({
			keys = { "p", "P", "gp", "gP" },
		})
	end,
})
