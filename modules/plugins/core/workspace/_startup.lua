-- The workspace file of the starting cwd (plugins/core/workspace), last: every module is set
-- up and lze has its specs, so the file can use all of it. Without a `.nvim.lua` this is a few
-- stats. Not headless: scripts and `:checkhealth` runs stay free of project code.
-- `nvim --workspace` (`vim.g.workspace_search_up`, ./default.nix): this one load searches upward
-- and makes the root the cwd; every later one (`:cd`, reload) only looks in the cwd.
local up = vim.g.workspace_search_up == true
vim.g.workspace_search_up = nil
if not vim.list_contains(vim.v.argv, "--headless") then
	workspace.reload(false, up)
end
