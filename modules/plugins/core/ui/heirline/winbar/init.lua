-- Winbar, one per window:   root  dir  file ● (side)
-- `(side)`: in a diffview, the rev the window shows (branch, INDEX, OURS, ...).
-- Evaluated with the drawn window as the current one. Which windows get one is decided in
-- ../init.lua (`disable_winbar_cb`).
heirline.bars.winbar = {
	---@param self Bar
	init = function(self)
		self.bufnr = vim.api.nvim_get_current_buf()
		self.win = vim.api.nvim_get_current_win()
	end,
	{ provider = " " },
	heirline.components.location,
	heirline.components.modified,
	heirline.components.diffview,
}
