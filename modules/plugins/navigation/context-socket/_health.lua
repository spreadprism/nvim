-- `:checkhealth context-socket` (plugins/navigation/context-socket): the socket's path, whether
-- this neovim serves it, and where the `last` link points.
local M = {}

function M.check()
	local health = vim.health
	health.start("context-socket")
	local tab, runtime = vim.env.HERDR_TAB_ID, vim.env.XDG_RUNTIME_DIR
	if not (vim.env.HERDR_ENV and tab and tab ~= "") then
		return health.info("not inside herdr (no `HERDR_ENV` / `HERDR_TAB_ID`): nothing served")
	end
	if not runtime or runtime == "" then
		return health.warn("`XDG_RUNTIME_DIR` is not set: nothing served")
	end
	local state = vim.g.context_socket
	if not state then
		return health.info("not started (it starts on DeferredUIEnter, never in a headless session)")
	end
	health.info("socket: " .. state.path)
	if state.state == "serving" then
		local stat = vim.uv.fs_lstat(state.path)
		if stat and stat.type == "socket" then
			health.ok("served by this neovim")
		else
			health.error("served by this neovim, but the socket file is gone")
		end
	elseif state.state == "taken" then
		health.info("served by another neovim of this herdr tab")
	else
		health.error("not served: " .. tostring(state.error))
	end
	local dir = vim.fs.dirname(state.path)
	local last = vim.uv.fs_readlink(dir .. "/last")
	if last then
		health.info(
			("last focused: %s/%s%s"):format(dir, last, last == vim.fs.basename(state.path) and " (this tab)" or "")
		)
	else
		health.info("last focused: none")
	end
end

return M
