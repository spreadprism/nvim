-- Picker, vim.ui.input, image. Loaded on the first `require("snacks")` (a picker keymap).
-- No notifier: messages and notifications are noice's (plugins/core/ui/noice).

lze.load({
	"snacks",
	after = function()
		require("snacks").setup({
			image = { enabled = true },
			input = { enabled = true },
			---@type snacks.picker.Config
			picker = {
				enabled = true,
				main = { file = false },
				matcher = { frecency = true },
				win = {
					input = {
						-- a picker opened from a pi.nvim window would inherit its `concealcursor=nvic`,
						-- which pi's winfix takes as its own window and resets (extra sign column)
						wo = { concealcursor = "nvc" },
						keys = {
							["<S-CR>"] = { "tab", mode = { "n", "i" } },
						},
					},
				},
				sources = {
					files = { layout = { preset = "select" } },
					grep = { layout = { preset = "telescope" } },
					lines = { layout = { preset = "ivy_split" } },
					lsp_symbols = { layout = { preset = "right" } },
					lsp_workspace_symbols = { layout = { preset = "telescope" } },
				},
			},
		})
	end,
})

-- `Snacks.picker.<source>()`; the `require` loads snacks (lze `on_require`)
---@param source string
local function pick(source)
	return function()
		require("snacks").picker[source]()
	end
end

wk.add({
	{ "<leader><leader>", pick("files"), mode = "n", desc = "Find files", hidden = true },
	{ "<M-g>", pick("grep"), mode = "n", desc = "Grep project" },
	{ "<M-f>", pick("lines"), mode = "n", desc = "Find in buffer" },
	{ "<leader>f", group = "find" },
	{ "<leader>fm", pick("marks"), mode = "n", desc = "Find marks" },
	{ "<leader>fh", pick("help"), mode = "n", desc = "Help" },
	{ "<leader>fH", pick("highlights"), mode = "n", desc = "Highlights" },
	{ "<leader>fl", pick("resume"), mode = "n", desc = "Last search" },
	{ "<leader>fb", pick("buffers"), mode = "n", desc = "Buffers" },
})
