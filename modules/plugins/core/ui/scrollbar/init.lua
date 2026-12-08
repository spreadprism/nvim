-- nvim-scrollbar v2 (its v1 options are rejected by `setup`). Same behavior as the old v1
-- config: hidden when the whole buffer is visible, marks for diagnostics and git hunks only.
lze.load({
	"scrollbar",
	event = "DeferredUIEnter",
	after = function()
		require("scrollbar").setup({
			scrollbar = {
				hide_if_all_visible = true,
				-- the background of treesitter-context's bar (plugins/core/treesitter/context), so both
				-- overlays match. v2 reads `ScrollbarThumb`, not the `ScrollbarHandle` colorschemes
				-- still define, and would default to `PmenuThumb`.
				thumb = {
					highlight = "TreesitterContext",
				},
				-- no "track" layer (v2 default: a `PmenuSbar` column behind the thumb, v1 had none):
				-- the cells without thumb or mark stay transparent
				layout = {
					columns = { { "thumb", "marks" } },
				},
			},
			providers = {
				cursor = false,
				-- v1 had no search (without hlslens) or marks handler
				search = false,
				marks = false,
				-- only once gitsigns is part of the config
				gitsigns = nixInfo(false, "settings", "cats", "gitsigns"),
			},
			exclude = {
				-- added to the defaults
				filetypes = { blame = true },
			},
		})
	end,
})
