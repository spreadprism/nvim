-- Only inside tmux. (Not lze's `enabled`: the `for_cat` handler overwrites it.) Its default
-- mappings (<C-h/j/k/l>, <C-\>) come from its plugin/ file; no setup.
if vim.env.TMUX then
	lze.load({
		"vim-tmux-navigator",
		event = "DeferredUIEnter",
	})
end
