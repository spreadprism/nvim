-- vtsls source actions, applied without a prompt.
---@param kind string
local function source_action(kind)
	return function()
		vim.lsp.buf.code_action({
			context = { only = { kind }, diagnostics = {} },
			apply = true,
		})
	end
end

vim.api.nvim_create_autocmd("FileType", {
	group = vim.api.nvim_create_augroup("typescript_actions", { clear = true }),
	pattern = { "typescript", "javascript", "typescriptreact", "javascriptreact" },
	callback = function(args)
		wk.add({
			{ "<localleader>o", source_action("source.organizeImports"), desc = "Organize imports", buffer = args.buf },
			{ "<localleader>a", source_action("source.addMissingImports.ts"), desc = "Add missing imports", buffer = args.buf },
			{ "<localleader>f", source_action("source.fixAll.ts"), desc = "Fix all", buffer = args.buf },
		})
	end,
})
