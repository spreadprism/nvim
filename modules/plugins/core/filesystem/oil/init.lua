require("oil").setup({
	use_default_keymaps = false,
	watch_for_changes = true,
	skip_confirm_for_simple_edits = true,
	keymaps = {
		["g?"] = "actions.show_help",
		["<CR>"] = "actions.select",
		["<S-CR>"] = "actions.select_vsplit",
		["<S-Tab>"] = "actions.select_tab",
		["K"] = "actions.preview",
		["-"] = "actions.parent",
		["<C-q>"] = "actions.close",
		["_"] = "actions.open_cwd",
		["."] = "actions.cd",
	},
	view_options = {
		show_hidden = true,
		natural_order = false,
	},
	win_options = {
		signcolumn = "number",
	},
	confirmation = {
		border = "rounded",
	},
})

-- hidden entries look like regular ones; relinked on every colorscheme change
local function link_hidden()
	vim.api.nvim_set_hl(0, "OilDirHidden", { link = "OilDir" })
	vim.api.nvim_set_hl(0, "OilFileHidden", { link = "OilFile" })
end
link_hidden()
vim.api.nvim_create_autocmd("ColorScheme", { callback = link_hidden })

require("oil-git").setup({
	show_directory_symbols = false,
	show_ignored_files = true,
	show_ignored_directories = true,
	symbols = {
		file = {
			added = "+",
			modified = "~",
			untracked = "?",
			ignored = "!",
			deleted = "-",
			renamed = "→",
			conflict = "!",
		},
	},
	highlights = {
		OilGitAdded = { fg = "#9ece6a" },
		OilGitModified = { fg = "#e0af68" },
		OilGitRenamed = { fg = "#cba6f7" },
		OilGitUntracked = { fg = "#7aa2f7" },
		OilGitIgnored = { fg = "#565F89" },
		OilGitDeleted = { fg = "#f7768e" },
		OilGitConflict = { fg = "#f7768e" },
	},
})

wk.add({
	-- `:Oil` alone opens the buffer's directory (the parent, from an oil buffer)
	{ "-", "<cmd>Oil<cr>", mode = "n", desc = "Open filesystem" },
	{
		"_",
		function()
			require("oil").open(vim.fn.getcwd())
		end,
		mode = "n",
		desc = "Open current working directory",
	},
})
