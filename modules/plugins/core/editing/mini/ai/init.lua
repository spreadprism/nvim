-- Text objects. On top of mini.ai's defaults, treesitter objects from the `textobjects` queries
-- of nvim-treesitter-textobjects (only for languages with a parser and those queries):
--   a assignment   f function   l loop   i conditional   c class   r return   p parameter
-- (`a` and `f` replace mini's argument and function call objects). No `an` / `il` / ... next /
-- last variants.
lze.load({
	{
		"mini.ai",
		event = "DeferredUIEnter",
		before = function()
			-- registered by plugins/core/treesitter/textobjects: its queries on the runtimepath
			lze.trigger_load("nvim-treesitter-textobjects")
		end,
		after = function()
			local ai = require("mini.ai")
			local ts = ai.gen_spec.treesitter
			ai.setup({
				mappings = {
					around_next = "",
					inside_next = "",
					around_last = "",
					inside_last = "",
				},
				custom_textobjects = {
					a = ts({ a = "@assignment.outer", i = "@assignment.inner" }),
					f = ts({ a = "@function.outer", i = "@function.inner" }),
					l = ts({ a = "@loop.outer", i = "@loop.inner" }),
					i = ts({ a = "@conditional.outer", i = "@conditional.inner" }),
					c = ts({ a = "@class.outer", i = "@class.inner" }),
					r = ts({ a = "@return.outer", i = "@return.inner" }),
					p = ts({ a = "@parameter.outer", i = "@parameter.inner" }),
				},
			})
		end,
	},
})
