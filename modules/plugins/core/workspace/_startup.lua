-- The workspace file of the starting cwd (plugins/core/workspace), last: every module is set
-- up and lze has its specs, so the file can use all of it. Without a `.nvim.lua` this is a few
-- stats. Not headless: an untrusted file prompts, with nobody to answer.
if not vim.list_contains(vim.v.argv, "--headless") then
	workspace.reload()
end
