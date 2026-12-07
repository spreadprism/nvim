-- Surroundings: `sa` add, `ds` delete, `cs` replace (vim-surround style); the other mappings
-- keep mini's defaults (`sf` / `sF` find, `sh` highlight, `sn` update `n_lines`). The mappings
-- are mini's own, set by `setup` with their descriptions.
lze.load({
	"mini.surround",
	event = "DeferredUIEnter",
	after = function()
		require("mini.surround").setup({
			mappings = {
				add = "sa",
				delete = "ds",
				replace = "cs",
			},
			n_lines = 50,
			-- the surrounding under the cursor, else the next one on the line
			search_method = "cover_or_next",
		})
	end,
})
