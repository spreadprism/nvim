-- Statusline (global, `laststatus=3`):
--   mode  git ┃ workspace direnv tasks debug ...... (hunk/hunks) lsp ┃ diagnostics tabs selection
-- One component per file in ./components. `mode_color` is shared by all of them.
local space = { provider = " " }

---@type table<string, string> first character of `mode()` -> color name (../init.lua)
local mode_colors = {
	n = "blue",
	i = "green",
	v = "purple",
	V = "purple",
	["\22"] = "purple", -- <C-v>
	s = "purple",
	S = "purple",
	["\19"] = "purple", -- <C-s>
	c = "orange",
	R = "orange",
	r = "orange",
	["!"] = "red",
	t = "red",
}

heirline.bars.statusline = {
	---@param self Bar
	init = function(self)
		self.bufnr = vim.api.nvim_get_current_buf()
	end,
	static = {
		mode_color = function()
			return mode_colors[vim.fn.mode()] or "blue"
		end,
	},
	heirline.components.mode,
	space,
	heirline.components.git,
	heirline.components.workspace,
	space,
	heirline.components.direnv,
	space,
	heirline.components.overseer,
	space,
	heirline.components.dap,
	{ provider = "%=" },
	heirline.components.diffcount,
	heirline.components.lsp,
	heirline.components.diagnostics,
	heirline.components.tabs,
	heirline.components.selection,
}
