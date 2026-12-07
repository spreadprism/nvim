-- tabout's <Tab> / <S-Tab> are its own insert mode mappings (set by `setup`). blink.cmp's
-- <Tab> / <S-Tab> (snippet jumps) fall back to them.
lze.load({
	"tabout",
	event = { "InsertEnter", "CmdlineEnter" },
	after = function()
		require("tabout").setup({
			act_as_shift_tab = true,
			tabouts = {
				{ open = "'", close = "'" },
				{ open = '"', close = '"' },
				{ open = "`", close = "`" },
				{ open = "(", close = ")" },
				{ open = "[", close = "]" },
				{ open = "{", close = "}" },
				{ open = "<", close = ">" },
			},
			exclude = { "fyler_finder" },
		})
	end,
})
