---@enum TroubleSeverity
local TroubleSeverity = {
	ERROR = 1,
	WARN = 2,
	INFO = 3,
	HINT = 4,
}

-- Toggle a severity filter in the trouble window: only that severity, or everything again.
---@param severity_switch TroubleSeverity
local function filter_switch(severity_switch)
	return function(view)
		local f = view:get_filter("severity")
		local severity = (f and f.filter.severity or 0)
		if severity ~= severity_switch then
			severity = severity_switch
		else
			severity = 0
		end
		view:filter({ severity = severity }, {
			id = "severity",
			template = "{hl:Title}Filter:{hl} {severity}",
			del = severity == 0,
		})
	end
end

-- `setup` creates `:Trouble`: lze's stub command loads the plugin, then runs the real one
lze.load({
	"trouble",
	cmd = "Trouble",
	after = function()
		require("trouble").setup({
			focus = true,
			auto_preview = false,
			-- keys inside the trouble window (its own mappings, with descriptions)
			keys = {
				["<cr>"] = "jump_close",
				["<Tab>"] = "preview",
				["<C-e>"] = { action = filter_switch(TroubleSeverity.ERROR), desc = "toggle errors" },
				["<C-w>"] = { action = filter_switch(TroubleSeverity.WARN), desc = "toggle warnings" },
				["<C-i>"] = { action = filter_switch(TroubleSeverity.INFO), desc = "toggle info" },
				["<C-h>"] = { action = filter_switch(TroubleSeverity.HINT), desc = "toggle hints" },
			},
		})
	end,
})

wk.add({
	{ "<M-d>", "<cmd>Trouble diagnostics toggle filter.buf=0<cr>", mode = "n", desc = "Diagnostics (buffer)" },
	{ "<M-D>", "<cmd>Trouble diagnostics toggle<cr>", mode = "n", desc = "Diagnostics" },
})
