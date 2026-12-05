-- Explorer agnostic keymaps. The selected explorer (./<name>/default.nix) implements each
-- feature by setting `info.filesystem_<feature>` to an ex command, `%s` = the directory.
-- A feature the explorer does not set gets no keymap.

---@param feature string
---@param dir fun(): string
---@param lhs string
---@param desc string
local function map(feature, dir, lhs, desc)
	local cmd = nixInfo(nil, "info", "filesystem_" .. feature)
	if type(cmd) ~= "string" then
		return
	end
	wk.add({
		{
			lhs,
			function()
				vim.cmd(cmd:format(vim.fn.fnameescape(dir())))
			end,
			mode = "n",
			desc = desc,
		},
	})
end

map("dir_buffer", function()
	local name = vim.api.nvim_buf_get_name(0)
	-- unnamed or non-file buffers (terminal, explorer, ...) fall back to the cwd
	if name == "" or vim.bo.buftype ~= "" then
		return vim.fn.getcwd()
	end
	return vim.fn.fnamemodify(name, ":p:h")
end, "-", "Open filesystem")

map("dir_cwd", vim.fn.getcwd, "_", "Open current working directory")
