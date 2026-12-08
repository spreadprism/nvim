-- everything open by default
vim.opt.foldlevel = 99
vim.opt.foldlevelstart = 99
vim.o.foldenable = true
vim.o.foldcolumn = "1"

lze.load({
	"origami",
	event = "DeferredUIEnter",
	after = function()
		require("origami").setup({
			foldtext = {
				lineCount = {
					template = "󰁂 %d",
					-- todo-comments' TODO color (plugins/core/ui/todo)
					hlgroup = "TodoFgTODO",
				},
				gitsignsCount = false,
				diagnosticsCount = false,
				disableOnFt = {
					"snacks_picker_input",
					"NeogitStatus",
				},
			},
			-- no automatic folding of comments / imports
			autoFold = {
				enabled = false,
			},
			-- no h / l / ^ / $ remaps
			foldKeymaps = {
				setup = false,
			},
		})
	end,
})
