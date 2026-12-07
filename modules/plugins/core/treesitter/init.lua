-- Treesitter highlighting for every buffer whose filetype has a parser (./default.nix lists
-- them). nvim-treesitter is loaded first, for its filetype -> parser names and query
-- predicates (its `plugin/` files); `lze.load` only registers it, it is never required.
lze.load({ "nvim-treesitter" })

vim.api.nvim_create_autocmd("FileType", {
	group = vim.api.nvim_create_augroup("treesitter_start", { clear = true }),
	callback = function(args)
		lze.trigger_load("nvim-treesitter")
		-- no parser for this filetype: keeps the regex syntax
		pcall(vim.treesitter.start, args.buf)
	end,
})
