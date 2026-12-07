-- Its mappings are its own defaults (set by `setup`, with descriptions).
lze.load({
	"marks",
	event = "DeferredUIEnter",
	after = function()
		require("marks").setup({})
		-- no highlight on the line number of a marked line (default: CursorLineNr)
		vim.api.nvim_set_hl(0, "MarkSignNumHL", {})
	end,
})
