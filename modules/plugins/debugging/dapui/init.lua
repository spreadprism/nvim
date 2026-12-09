lze.load({
	"dapui",
	after = function()
		local dapui = require("dapui")
		dapui.setup({
			floating = {
				border = "rounded",
			},
		})
		-- the repl and the console can be opened before a session starts
		---@diagnostic disable-next-line: inject-field
		dapui.elements.repl.allow_without_session = true
		---@diagnostic disable-next-line: inject-field
		dapui.elements.console.allow_without_session = true
	end,
})

-- a dapui element in a centered float, 90% x 80% of the editor
---@param element string
local function open(element)
	return function()
		require("dapui").float_element(element, {
			width = math.floor(vim.o.columns * 0.9),
			height = math.floor(vim.o.lines * 0.8),
			enter = true,
			position = "center",
		})
	end
end

-- the `<leader>d` group is plugins/debugging/dap's
wk.add({
	{
		"<leader>de",
		function()
			require("dapui").eval()
		end,
		mode = "n",
		desc = "Eval",
	},
	{ "<leader>dr", open("repl"), mode = "n", desc = "Open repl" },
	{ "<leader>dc", open("console"), mode = "n", desc = "Open console" },
})
