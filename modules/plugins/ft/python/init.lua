---@type vim.api.keyset.create_autocmd.callback_args
local args = ...

-- Color ONLY the string prefix letters (f, r, b, rb, ...) as `@string.prefix`. The python
-- grammar's `string_start` node spans the whole `f"` opener, so an extmark goes over just the
-- leading letters (everything before the opening quote) instead of using a treesitter capture.
local ns = vim.api.nvim_create_namespace("string_prefix_letters")

---@param buf integer
local function highlight_prefixes(buf)
	if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].filetype ~= "python" then
		return
	end
	local ok, parser = pcall(vim.treesitter.get_parser, buf, "python")
	if not ok or not parser then
		return
	end
	vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	local tree = parser:parse()[1]
	if not tree then
		return
	end
	local query = vim.treesitter.query.parse("python", "(string_start) @s")
	for _, node in query:iter_captures(tree:root(), buf, 0, -1) do
		local sr, sc, er = node:range()
		-- leading letters before the quote (e.g. "f", "rb"); nil for plain quotes
		local prefix = vim.treesitter.get_node_text(node, buf):match("^%a+")
		if prefix and sr == er then
			vim.api.nvim_buf_set_extmark(buf, ns, sr, sc, {
				end_row = sr,
				end_col = sc + #prefix,
				hl_group = "@string.prefix",
				priority = 200,
			})
		end
	end
end

local function refresh()
	vim.schedule(function()
		highlight_prefixes(args.buf)
	end)
end

vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "InsertLeave" }, {
	group = vim.api.nvim_create_augroup("string_prefix_letters_" .. args.buf, { clear = true }),
	buffer = args.buf,
	callback = refresh,
})
refresh()
