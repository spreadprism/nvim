-- Workspace (plugins/core/workspace): the state of the workspace file, as an icon.
--   󰨝 grey    no `.nvim.lua` in the cwd (at startup with `nvim --workspace`: up to `~`)
--   󰕮 grey    loaded (or empty: only a root marker)
--   󰕮 blue    running
--   󰕮 orange  not trusted: open it, `:trust`, <localleader>r
--   󰕮 red     it failed
-- The state is `workspace.state`; `User WorkspaceState` is fired when it changes.
local NONE, FOUND = "󰨝", "󰕮"

local colors = { running = "blue", untrusted = "warning", failed = "error" }

vim.api.nvim_create_autocmd("User", {
	group = vim.api.nvim_create_augroup("statusline_workspace", { clear = true }),
	pattern = "WorkspaceState",
	callback = heirline.redraw,
})

---@return WorkspaceState
local function state()
	return _G.workspace and workspace.state or "none"
end

heirline.components.workspace = {
	provider = function()
		return state() == "none" and NONE or FOUND
	end,
	hl = function()
		local color = colors[state()]
		return color and { fg = color } or "Comment"
	end,
}
