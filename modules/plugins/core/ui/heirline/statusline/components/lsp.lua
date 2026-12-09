-- LSP: names of the clients attached to the drawn buffer, then a separator.
-- The names are computed when a client attaches / detaches, never on redraw.
--
-- Other modules change how a server is shown (`heirline.lsp`):
--   heirline.lsp.display.<server> = false                    hidden
--   heirline.lsp.display.<server> = function(client, bufnr)  its text (nil / false: hidden),
--                                                            evaluated on (de)attach only
--   heirline.lsp.refresh()   recompute every buffer, when what a display shows changed

---@alias LspDisplay false | fun(client: vim.lsp.Client, bufnr: integer): string|false|nil

---@type table<integer, string> by buffer, "" when none
local names = {}

---@type table<string, LspDisplay> by server name
local display = {}

---@param client vim.lsp.Client
---@param bufnr integer
---@return string|false|nil
local function show(client, bufnr)
	local d = display[client.name]
	if d == nil then
		return client.name
	end
	return d and d(client, bufnr)
end

---@param bufnr integer
local function refresh(bufnr)
	if not vim.api.nvim_buf_is_valid(bufnr) then
		names[bufnr] = nil
		return
	end
	local list = {}
	for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
		local name = show(client, bufnr)
		if name then
			list[#list + 1] = name
		end
	end
	names[bufnr] = table.concat(list, ", ")
	heirline.redraw()
end

---@class HeirlineLsp
---@field display table<string, LspDisplay> by server name
---@field refresh fun() recompute the names of every buffer
heirline.lsp = {
	display = display,
	refresh = function()
		for bufnr in pairs(names) do
			refresh(bufnr)
		end
	end,
}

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
