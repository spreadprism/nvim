-- LSP: names of the clients attached to the drawn buffer, then a separator.
-- The names are computed when a client attaches / detaches, never on redraw.

---@type table<integer, string> by buffer, "" when none
local names = {}

---@param bufnr integer
local function refresh(bufnr)
	if not vim.api.nvim_buf_is_valid(bufnr) then
		names[bufnr] = nil
		return
	end
	local list = vim.tbl_map(function(client)
		return client.name
	end, vim.lsp.get_clients({ bufnr = bufnr }))
	names[bufnr] = table.concat(list, ", ")
	heirline.redraw()
end

local group = vim.api.nvim_create_augroup("statusline_lsp", { clear = true })
vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, {
	group = group,
	callback = function(args)
		-- on LspDetach the client is still listed: look once the event is over
		vim.schedule(function()
			refresh(args.buf)
		end)
	end,
})
vim.api.nvim_create_autocmd("BufWipeout", {
	group = group,
	callback = function(args)
		names[args.buf] = nil
	end,
})

heirline.components.lsp = {
	---@param self Bar
	condition = function(self)
		return (names[self.bufnr] or "") ~= ""
	end,
	{
		---@param self Bar
		provider = function(self)
			return names[self.bufnr]
		end,
		hl = { fg = "fg_dark" },
	},
	{
		provider = " ┃ ",
		---@param self Bar
		hl = function(self)
			return { fg = self.mode_color() }
		end,
	},
}
