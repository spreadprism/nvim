-- NVIM_PROFILE=start nvim: record from here on, stop with <leader>=p once loaded.
-- Any other value only times autocmds, for recordings started later with <leader>=p.
local mode = os.getenv("NVIM_PROFILE")
if mode then
	require("profile").instrument_autocmds()
	if mode:lower():match("^start") then
		require("profile").start("*")
	end
end
