lze.load({
	"blink.indent",
	event = "BufEnter",
	after = function()
		require("blink.indent").setup({
			blocked = {
				filetypes = {
					include_defaults = true,
					"fyler_finder",
				},
			},
			-- no scope text objects (`ii` / `ai`)
			mappings = {
				object_scope = "",
				object_scope_with_border = "",
			},
			-- only the current scope, no guide on every level
			static = {
				enabled = false,
			},
			scope = {
				char = "¦",
				highlights = { "BlinkIndentScope" },
			},
		})
	end,
})
