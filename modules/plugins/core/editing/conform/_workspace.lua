-- Workspace tracker (plugins/core/workspace): the `fmt` global of a workspace file, overrides
-- of the formatters run on save, by filetype (./init.lua resolves them on each save):
--   fmt.java = false                     -- no formatting on save, not even "*" / the LSP
--   fmt.java = { "google-java-format" }  -- these instead of nix's (conform names), no LSP
--   fmt.java = {}                        -- no own formatter: the LSP's, then "*"
--   fmt["*"] = false                     -- no trim_whitespace (the "*" formatters) anywhere
-- Each assignment is undone (the previous value put back) when the workspace file is unloaded.
-- Does not load conform. Types: ./_meta.lua.
---@param ws WorkspaceTracker
return function(ws)
	ws.ft_overrides("fmt", require("workspace-format").overrides, "formatter names")
end
