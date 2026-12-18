-- Adapters come from nix (`dap.adapters`, ./default.nix).
local info = nixInfo({}, "info", "dap")

lze.load({
	"dap",
	after = function()
		vim.fn.sign_define("DapBreakpoint", { text = "", texthl = "ErrorMsg", linehl = "", numhl = "" })
		vim.fn.sign_define("DapBreakpointRejected", { text = "", texthl = "ErrorMsg", linehl = "", numhl = "" })
		vim.fn.sign_define("DapBreakpointCondition", { text = "", texthl = "ErrorMsg", linehl = "", numhl = "" })
		vim.fn.sign_define("DapLogPoint", { text = "", texthl = "DiagnosticSignInfo", linehl = "", numhl = "" })
		-- the stopped line: an arrow over the breakpoint's dot (a sign without text leaves the column
		-- to the one below it), and a background on the line (a linehl fg loses to treesitter's).
		-- The glyph as an escape: a literal private-use character gets stripped by some tools.
		vim.fn.sign_define(
			"DapStopped",
			{ text = "", texthl = "DapStoppedSign", linehl = "DapStoppedLine", numhl = "" }
		)

		local dap = require("dap")
		for name, adapter in pairs(info.adapters or {}) do
			dap.adapters[name] = adapter.config
			for _, alias in ipairs(adapter.aliases or {}) do
				dap.adapters[alias] = adapter.config
			end
		end

		-- Order the `dap.continue()` configuration picker by recency (most recently used first)
		-- instead of definition order. Session-only, keyed by config name.
		local ui = require("dap.ui")
		local pick_if_many = ui.pick_if_many
		local last_used = nil

		---@diagnostic disable-next-line: duplicate-set-field
		function ui.pick_if_many(items, prompt, label_fn, cb)
			if type(items) == "table" and #items > 1 and last_used then
				local sorted = {}
				for _, item in ipairs(items) do
					if label_fn(item) == last_used then
						table.insert(sorted, 1, item)
					else
						table.insert(sorted, item)
					end
				end
				items = sorted
			end

			return pick_if_many(items, prompt, label_fn, function(choice)
				if choice ~= nil then
					last_used = label_fn(choice)
				end
				return cb(choice)
			end)
		end

		-- for the modules that extend dap once it is loaded (virtual text, overseer, ...)
		vim.api.nvim_exec_autocmds("User", { pattern = "DapSetup", modeline = false })
	end,
})

-- `require("dap").<fn>()`; the `require` loads dap (lze `on_require`)
---@param fn string
local function dap(fn)
	return function()
		require("dap")[fn]()
	end
end

wk.add({
	{ "<F5>", dap("continue"), mode = "n", desc = "DAP start / continue" },
	{ "<F10>", dap("step_over"), mode = "n", desc = "DAP step over" },
	{ "<F11>", dap("step_into"), mode = "n", desc = "DAP step into" },
	{ "<F12>", dap("step_out"), mode = "n", desc = "DAP step out" },
	{ "<leader>d", group = "dap" },
	{ "<leader>db", dap("toggle_breakpoint"), mode = "n", desc = "Toggle breakpoint" },
	{ "<leader>dg", dap("run_to_cursor"), mode = "n", desc = "Go to cursor" },
	{ "<leader>ds", dap("terminate"), mode = "n", desc = "Stop current session" },
	{ "<leader>dl", dap("run_last"), mode = "n", desc = "Run last" },
})
