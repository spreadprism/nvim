-- Mode: a one cell block in the mode's color (`mode_color`, ../init.lua). The other components
-- use the same color, so the whole bar is redrawn when the mode changes.
vim.api.nvim_create_autocmd("ModeChanged", {
	group = vim.api.nvim_create_augroup("statusline_mode", { clear = true }),
	callback = heirline.redraw,
})

heirline.components.mode = {
	provider = " ",
	---@param self Bar
	hl = function(self)
		return { bg = self.mode_color() }
	end,
}
