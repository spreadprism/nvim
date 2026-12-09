-- direnv (plugins/core/direnv): the state of the cwd's `.envrc`, as an icon.
--   󱂀 grey    no `.envrc`
--   󱁿 grey    loaded
--   󱁿 blue    being evaluated
--   󱁿 orange  it failed (`:DirenvInfo` shows the error)
--   󱁿 red     not allowed: open it, `:DirenvAllow`
-- The state is `direnv.state`; `User DirenvState` is fired when it changes.
local NONE, FOUND = "󱂀", "󱁿"

local colors = { running = "blue", failed = "warning", blocked = "error" }

vim.api.nvim_create_autocmd("User", {
	group = vim.api.nvim_create_augroup("statusline_direnv", { clear = true }),
	pattern = "DirenvState",
	callback = heirline.redraw,
})

heirline.components.direnv = {
	-- the direnv module is not part of this config
	condition = function()
		return _G.direnv ~= nil
	end,
	provider = function()
		return direnv.state == "none" and NONE or FOUND
	end,
	hl = function()
		local color = colors[direnv.state]
		return color and { fg = color } or "Comment"
	end,
}
