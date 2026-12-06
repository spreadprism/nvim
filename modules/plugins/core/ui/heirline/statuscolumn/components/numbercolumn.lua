-- Line number, right aligned with one space before the text. Follows `number` /
-- `relativenumber`; with `signcolumn=number` the line's sign replaces the number.
-- Reads `self.bufnr` (set by the bar's `init`).

-- highest priority sign of a line, as statuscolumn text
---@param bufnr integer
---@param lnum integer 1-based
---@return string?
local function number_sign(bufnr, lnum)
	local row = lnum - 1
	local marks = vim.api.nvim_buf_get_extmarks(bufnr, -1, { row, 0 }, { row, -1 }, { details = true, type = "sign" })
	local best
	for _, mark in ipairs(marks) do
		local sign = mark[4]
		if sign.sign_text and (not best or best.priority < sign.priority) then
			best = sign
		end
	end
	if not best then
		return nil
	end
	if best.sign_hl_group then
		return "%#" .. best.sign_hl_group .. "#" .. best.sign_text .. "%*"
	end
	return best.sign_text
end

heirline.components.numbercolumn = {
	condition = function()
		return vim.wo.number or vim.wo.relativenumber
	end,
	---@param self Bar
	provider = function(self)
		-- wrapped / virtual lines get no number
		if vim.v.virtnum ~= 0 then
			return "%= "
		end
		local lnum, relnum = vim.v.lnum, vim.v.relnum
		local sign = vim.wo.signcolumn:find("nu") and number_sign(self.bufnr, lnum)
		if sign then
			return "%=" .. sign .. " "
		end
		local num
		if not vim.wo.relativenumber then
			num = lnum
		elseif relnum > 0 then
			num = relnum
		else
			-- cursor line: absolute number with `number`, else 0
			num = vim.wo.number and lnum or 0
		end
		return "%=" .. num .. " "
	end,
}
