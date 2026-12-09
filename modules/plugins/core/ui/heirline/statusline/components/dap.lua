-- Debug session (nvim-dap): an icon, grey without a session, blue while it starts, green once
-- initialized, then with the configuration's name.
--
-- Never loads dap. nvim-dap only has one autocmd, `User DapProgressUpdate` (adapter start,
-- session start / stop, progress reports), fired before the session exists: it tells us dap
-- got loaded. From there its listeners redraw the bar on what changes the session state.
local SYMBOL = ""
local LISTENER = "statusline_dap"

-- events / requests after which the session state may have changed
local events = {
	"event_initialized",
	"event_stopped",
	"event_continued",
	"event_terminated",
	"event_exited",
	"attach",
	"launch",
	"disconnect",
	"terminate",
}

local attached = false

vim.api.nvim_create_autocmd("User", {
	group = vim.api.nvim_create_augroup("statusline_dap", { clear = true }),
	pattern = "DapProgressUpdate",
	callback = function()
		if not attached and package.loaded.dap then
			attached = true
			local dap = require("dap")
			dap.listeners.on_session[LISTENER] = heirline.redraw
			for _, event in ipairs(events) do
				dap.listeners.after[event][LISTENER] = heirline.redraw
			end
		end
		heirline.redraw()
	end,
})

heirline.components.dap = {
	---@param self Bar
	init = function(self)
		self.session = package.loaded.dap and require("dap").session() or nil
	end,
	---@param self Bar
	provider = function(self)
		if not self.session then
			return SYMBOL
		end
		local name = self.session.config and self.session.config.name or ""
		return SYMBOL .. " (" .. name .. ")"
	end,
	---@param self Bar
	hl = function(self)
		if not self.session then
			return "Comment"
		end
		return { fg = self.session.initialized and "green" or "blue" }
	end,
}
