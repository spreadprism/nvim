-- Status column: signs, then line numbers. Evaluated once per drawn line, with the drawn
-- window as the current one.
heirline.bars.statuscolumn = {
	---@param self Bar
	init = function(self)
		self.bufnr = vim.api.nvim_get_current_buf()
	end,
	heirline.components.signcolumn,
	heirline.components.numbercolumn,
}
