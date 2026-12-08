lze.load({
	"todo-comments",
	event = "DeferredUIEnter",
	after = function()
		require("todo-comments").setup({
			signs = false,
			highlight = {
				-- only the keyword is colored, no background
				keyword = "fg",
				multiline = true,
				-- vim regex, also matching `TODO(name):`
				pattern = [[.*<((KEYWORDS)%(\(.{-1,}\))?):]],
			},
			keywords = {
				TODO = { color = "todo" },
			},
			colors = {
				todo = { "@comment.todo", "#7AA2F7" },
			},
			search = {
				-- ripgrep regex, also matching `TODO(name):`
				pattern = [[\b(KEYWORDS)(\(\w*\))*:]],
			},
		})
	end,
})
