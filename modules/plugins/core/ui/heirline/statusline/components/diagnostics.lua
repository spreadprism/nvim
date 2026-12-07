-- Diagnostics: error / warning / info counts of the whole workspace (every buffer).
-- Counted once per DiagnosticChanged, never on redraw.
local symbols = nixInfo({}, "info", "symbols")
-- `vim.diagnostic.severity`'s values: reading that table would load vim.diagnostic at startup
local severity = { ERROR = 1, WARN = 2, INFO = 3 }

---@type table<integer, integer> by severity
local counts = {}

vim.api.nvim_create_autocmd("DiagnosticChanged", {
	group = vim.api.nvim_create_augroup("statusline_diagnostics", { clear = true }),
	callback = function()
		counts = vim.diagnostic.count(nil)
		heirline.redraw()
	end,
})

---@param level integer
---@param symbol string?
---@param color string
---@return Bar
local function count(level, symbol, color)
	return {
		provider = function()
			return (symbol or "") .. " " .. (counts[level] or 0) .. " "
		end,
		hl = { fg = color },
	}
end

heirline.components.diagnostics = {
	count(severity.ERROR, symbols.error, "error"),
	count(severity.WARN, symbols.warning, "warning"),
	count(severity.INFO, symbols.info, "info"),
}
