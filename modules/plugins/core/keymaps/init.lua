
wk.add({
	{ ";;", "<Esc>", mode = { "i", "v" }, desc = "Escape" },
	{ ";;", "<C-\\><C-n>", mode = "t", desc = "Escape" },
	{ "<C-q>", "<cmd>q<cr>", desc = "Quit" },
	{ "<M-v>", "<C-v>", desc = "Raw char" },

	-- Navigation
	{ "L", "g_", mode = { "n", "v", "o" }, desc = "Move cursor to last non-whitespace character" },
	{ "H", "^", mode = { "n", "v", "o" }, desc = "Move cursor to first non-whitespace character" },
	{ "<M-o>", "%", mode = { "n", "v", "o" }, desc = "Move cursor to matching" },

	-- Code manipulation
	{ "Y", '"+y', mode = "v", desc = "Yank to clipboard" },
	{ "<M-J>", "Vyp", desc = "Duplicate line down" },
	{ "<M-K>", "VyP", desc = "Duplicate line up" },
	{ "<Tab>", ">gv", mode = "v", desc = "Indent" },
	{ "<S-Tab>", "<gv", mode = "v", desc = "Unindent" },

	-- Tabs
	{ "<M-Tab>", "<cmd>tab split<cr>", desc = "New tab with current buffer" },
})

local function cmd(c)
	return function()
		pcall(vim.api.nvim_command, c)
	end
end

for i = 1, 9 do
	wk.add({ { "<M-S-" .. i .. ">", cmd("tabn " .. i), desc = "Go to tab " .. i } })
end
