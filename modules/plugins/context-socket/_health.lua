-- `:checkhealth context-socket` (plugins/navigation/context-socket): the socket's path, whether
-- this neovim serves it, the other neovims of its tab, and where the `last` links point.
local M = {}

function M.check()
	local health = vim.health
	local uv = vim.uv
	health.start("context-socket")
	local pane, runtime = vim.env.HERDR_PANE_ID, vim.env.XDG_RUNTIME_DIR
	if not (vim.env.HERDR_ENV and pane and pane ~= "") then
		return health.info("not inside a herdr pane (no `HERDR_ENV` / `HERDR_PANE_ID`): nothing served")
	end
	if not runtime or runtime == "" then
		return health.warn("`XDG_RUNTIME_DIR` is not set: nothing served")
	end
	local state = vim.g.context_socket
	if not state then
		return health.info("not started (it starts on DeferredUIEnter, never in a headless session)")
	end
	if state.path == vim.NIL then
		return health.error("not served: " .. tostring(state.error))
	end
	health.info("socket: " .. state.path)
	if state.state == "serving" then
		local stat = uv.fs_lstat(state.path)
		if stat and stat.type == "socket" then
			health.ok("served by this neovim")
		else
			health.error("served by this neovim, but the socket file is gone")
		end
	elseif state.state == "taken" then
		health.info("served by another neovim of this herdr pane")
	else
		health.error("not served: " .. tostring(state.error))
	end

	local dir, name = vim.fs.dirname(state.path), vim.fs.basename(state.path)
	local others = {}
	for entry, kind in vim.fs.dir(dir) do
		if kind == "socket" and entry ~= name then
			others[#others + 1] = entry
		end
	end
	health.info("other neovims of this tab: " .. (#others > 0 and table.concat(others, ", ") or "none"))

	local tab_last = uv.fs_readlink(dir .. "/last")
	health.info(
		"last focused in this tab: " .. (tab_last and (tab_last .. (tab_last == name and " (this one)" or "")) or "none")
	)
	local last = uv.fs_readlink(state.root .. "/last")
	health.info(
		"last focused anywhere: "
			.. (last and (state.root .. "/" .. last .. (state.root .. "/" .. last == state.path and " (this one)" or "")) or "none")
	)
end

return M
