-- Search and replace. <M-r> searches the project, or the directory a file explorer shows;
-- <M-R> the current file. In visual mode both start from the selection.

-- directory shown by the file explorer of the current buffer, nil elsewhere
---@return string?
local function explorer_dir()
	local ft = vim.bo.filetype
	if ft == "oil" then
		return require("oil").get_current_dir()
	elseif ft == "fyler_finder" then
		return require("fyler").getcwd()
	end
end

lze.load({
	"grug-far",
	cmd = "GrugFar",
	after = function()
		require("grug-far").setup({
			startInInsertMode = false,
		})
	end,
})

wk.add({
	{
		"<M-r>",
		function()
			local dir = explorer_dir()
			require("grug-far").open(dir and { prefills = { paths = dir } } or nil)
		end,
		mode = "n",
		desc = "Search / replace (project, or the explorer's dir)",
	},
	{
		"<M-R>",
		function()
			require("grug-far").open({ prefills = { paths = vim.fn.expand("%") } })
		end,
		mode = "n",
		desc = "Search / replace in the current file",
	},
	{
		"<M-r>",
		function()
			require("grug-far").with_visual_selection()
		end,
		mode = "v",
		desc = "Search / replace the selection",
	},
	{
		"<M-R>",
		function()
			-- linewise (V): replace within the selected lines, charwise (v): search the selection
			require("grug-far").with_visual_selection({ visualSelectionUsage = "auto-detect" })
		end,
		mode = "v",
		desc = "Search / replace within the selection",
	},
})
