-- Modified: a marker after the location while the buffer has unsaved changes.
local symbols = nixInfo({}, "info", "symbols")

heirline.components.modified = {
	---@param self Bar
	condition = function(self)
		return vim.bo[self.bufnr].modified
	end,
	provider = " " .. (symbols.modified or "+"),
}
