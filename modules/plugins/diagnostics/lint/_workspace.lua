-- Workspace tracker (plugins/core/workspace): the `lint` global of a workspace file, overrides
-- of the linters run on write, by filetype (./init.lua resolves them on each write):
--   lint.java = false              -- no linting on write, not even the "*" linters
--   lint.java = { "checkstyle" }   -- these instead of nix's (nvim-lint names)
--   lint["*"] = false              -- no "*" linters anywhere
-- Each assignment is undone (the previous value put back) when the workspace file is unloaded.
-- Does not load nvim-lint. Types: ./_meta.lua.
---@param ws WorkspaceTracker
return function(ws)
	ws.ft_overrides("lint", require("workspace-lint").overrides, "linter names")
end
