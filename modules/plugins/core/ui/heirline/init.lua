-- Color names the components use (`hl = { fg = "blue" }`), taken from the colorscheme's own
-- highlight groups so they follow whichever scheme is active.
---@return table<string, string|integer>
local function colors()
	local hl = require("heirline.utils").get_highlight
	return {
		blue = hl("Function").fg,
		green = hl("String").fg,
		purple = hl("Statement").fg,
		orange = hl("Constant").fg,
		red = hl("DiagnosticError").fg,
		error = hl("DiagnosticError").fg,
		warning = hl("DiagnosticWarn").fg,
		info = hl("DiagnosticInfo").fg,
		fg_dark = hl("StatusLine").fg,
		fg_gutter = hl("LineNr").fg,
		-- text on a mode colored block
		black = hl("TabLineFill").bg or "#15161e",
	}
end

--- Windows without a winbar: buffers that aren't a file or an explorer.
---@param args vim.api.keyset.create_autocmd.callback_args
---@return boolean
local function no_winbar(args)
	return require("heirline.conditions").buffer_matches({
		buftype = { "nofile", "prompt", "help", "quickfix", "terminal" },
		filetype = { "^git.*", "^$" },
	}, args.buf)
end

-- one global statusline instead of one per window; set right away so the layout doesn't
-- change when heirline arrives
vim.o.laststatus = 3

lze.load({
	"heirline",
	event = "UIEnter",
	after = function()
		local hl = require("heirline")
		hl.load_colors(colors())
		vim.api.nvim_create_autocmd("ColorScheme", {
			group = vim.api.nvim_create_augroup("heirline_colors", { clear = true }),
			callback = function()
				require("heirline.utils").on_colorscheme(colors())
			end,
		})
		-- a bar no file set stays nil, so heirline leaves that option alone
		---@diagnostic disable-next-line: param-type-mismatch, missing-fields
		hl.setup({
			statusline = heirline.bars.statusline,
			winbar = heirline.bars.winbar,
			statuscolumn = heirline.bars.statuscolumn,
			tabline = heirline.bars.tabline,
			opts = { disable_winbar_cb = no_winbar },
		})
		-- heirline gives windows their winbar from an autocmd (UIEnter, BufWinEnter, ...);
		-- this UIEnter is already running, so run it for the windows that exist
		if heirline.bars.winbar then
			vim.api.nvim_exec_autocmds("UIEnter", { group = "Heirline_init_winbar", modeline = false })
		end
	end,
})
