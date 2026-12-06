-- Selection: `chars:lines` of the visual selection (`0:0` outside visual mode), as a block in
-- the mode's color. Only the selected text is read, and only while in visual mode.
local visual = { v = true, V = true, ["\22"] = true }

heirline.components.selection = {
	provider = function()
		local chars, lines = 0, 0
		local mode = vim.fn.mode()
		if visual[mode] then
			local region = vim.fn.getregion(vim.fn.getpos("v"), vim.fn.getpos("."), { type = mode })
			lines = #region
			for _, line in ipairs(region) do
				chars = chars + #line
			end
		end
		return " " .. chars .. ":" .. lines .. " "
	end,
	---@param self Bar
	hl = function(self)
		return { fg = "black", bg = self.mode_color(), bold = true }
	end,
}
