-- NVIM_PROFILE=start nvim: record from here on, stop with <leader>=p once loaded.
-- Any other value only times autocmds, for recordings started later with <leader>=p.
-- Markers in the trace: "init.lua end" (./finish.lua), "UIEnter" and "DeferredUIEnter", see
-- `profile_mark`.
local mode = os.getenv("NVIM_PROFILE")
if mode then
	local profile = require("profile")
	profile.instrument_autocmds()
	if mode:lower():match("^start") then
		profile.start("*")
	end

	local util = require("profile.util")
	--- Adds a marker to the trace: an instant event on neovim's own thread track.
	--- (`profile.log_instant` writes them with global scope, which perfetto shows on a
	--- separate "Unnamed SliceTrack" instead of in the process.)
	---@param name string
	function _G.profile_mark(name)
		require("profile.instrument").add_event({
			name = name,
			cat = "marker",
			ph = "i",
			s = "t", -- thread scope
			pid = util.get_process_id(),
			tid = util.get_thread_id(),
			ts = require("profile.clock")(),
		})
	end

	vim.api.nvim_create_autocmd("UIEnter", {
		once = true,
		callback = function()
			profile_mark("UIEnter")
		end,
	})
	-- lze's deferred event (`User DeferredUIEnter`, scheduled from UIEnter). Registered before
	-- any lze spec, so the marker sits right before the plugins loaded on it.
	vim.api.nvim_create_autocmd("User", {
		pattern = "DeferredUIEnter",
		once = true,
		callback = function()
			profile_mark("DeferredUIEnter")
		end,
	})
end
