-- <M-w> words, <M-;> lines (in a file explorer <M-w> is lines too). f / F / t / T hop to a char
-- of the current line instead of jumping to the first one.
lze.load({
	"hop",
	after = function()
		require("hop").setup()
	end,
})

-- `require("hop").<fn>(opts)` with hop's HintDirection: "after" / "before" the cursor
---@param fn string
---@param opts? table
---@param direction? "after"|"before"
local function hop(fn, opts, direction)
	return function()
		opts = opts or {}
		if direction then
			local dir = require("hop.hint").HintDirection
			opts.direction = direction == "after" and dir.AFTER_CURSOR or dir.BEFORE_CURSOR
		end
		require("hop")[fn](opts)
	end
end

local nx = { "n", "x" }

wk.add({
	{ "<M-w>", hop("hint_words"), mode = nx, desc = "Hop to word" },
	{ "<M-;>", hop("hint_lines"), mode = nx, desc = "Hop to line" },
	{ "f", hop("hint_char1", { current_line_only = true }, "after"), mode = nx, desc = "Hop to char" },
	{ "F", hop("hint_char1", { current_line_only = true }, "before"), mode = nx, desc = "Hop to char (backward)" },
	{
		"t",
		hop("hint_char1", { current_line_only = true, hint_offset = -1 }, "after"),
		mode = nx,
		desc = "Hop before char",
	},
	{
		"T",
		hop("hint_char1", { current_line_only = true, hint_offset = 1 }, "before"),
		mode = nx,
		desc = "Hop after char (backward)",
	},
})

-- a file explorer lists one entry per line: <M-w> hops to a line there
vim.api.nvim_create_autocmd("FileType", {
	group = vim.api.nvim_create_augroup("hop_explorer", { clear = true }),
	pattern = "fyler_finder",
	callback = function(args)
		wk.add({ { "<M-w>", hop("hint_lines"), mode = nx, desc = "Hop to line", buffer = args.buf } })
	end,
})
