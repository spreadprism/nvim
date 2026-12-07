-- `<C-w>r` (neovim's "rotate windows", replaced) enters the WinResize submode. The submode's
-- mappings are submode's own (set by `create`, with their descriptions).
lze.load({
	{ "submode" },
	{
		"smart-splits",
		event = "DeferredUIEnter",
		after = function()
			local splits = require("smart-splits")
			require("submode").create("WinResize", {
				mode = "n",
				enter = "<C-w>r",
				leave = { "<Esc>", "q", "<C-c>" },
				hook = {
					on_enter = function()
						vim.notify("Use { h, j, k, l } or { <Left>, <Down>, <Up>, <Right> } to resize the window")
					end,
					on_leave = function()
						vim.notify("")
					end,
				},
				default = function(register)
					register("h", splits.resize_left, { desc = "Resize left" })
					register("j", splits.resize_down, { desc = "Resize down" })
					register("k", splits.resize_up, { desc = "Resize up" })
					register("l", splits.resize_right, { desc = "Resize right" })
					register("<Left>", splits.resize_left, { desc = "Resize left" })
					register("<Down>", splits.resize_down, { desc = "Resize down" })
					register("<Up>", splits.resize_up, { desc = "Resize up" })
					register("<Right>", splits.resize_right, { desc = "Resize right" })
				end,
			})
		end,
	},
})
