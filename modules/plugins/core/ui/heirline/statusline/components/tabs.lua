-- Tabs: one number per tab page, the current one in the mode's color. Hidden with one tab.
-- The number of tabs varies, so the children are rebuilt on each redraw (a few table inserts).
heirline.components.tabs = {
	condition = function()
		return #vim.api.nvim_list_tabpages() > 1
	end,
	---@param self Bar
	init = function(self)
		local current = vim.api.nvim_get_current_tabpage()
		local numbers = {}
		for i, tab in ipairs(vim.api.nvim_list_tabpages()) do
			numbers[i] = {
				provider = " " .. i .. " ",
				hl = { fg = tab == current and self.mode_color() or "fg_gutter" },
			}
		end
		self.child = self:new(numbers, 1)
	end,
	provider = function(self)
		return self.child:eval()
	end,
}
