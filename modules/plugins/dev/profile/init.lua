-- <leader>=p: start a recording of every lua module, or stop it and export the trace.
-- View it in https://ui.perfetto.dev or chrome://tracing. Traces grow fast: keep them short.
local function toggle()
	local profile = require("profile")
	if not profile.is_recording() then
		profile.start("*")
		vim.notify("profile: recording")
		return
	end
	profile.stop()
	vim.ui.input({ prompt = "Save profile to: ", completion = "file", default = "profile.json" }, function(file)
		if file and file ~= "" then
			profile.export(file)
			vim.notify("profile: wrote " .. file)
		end
	end)
end

wk.add({
	{ "<leader>=", group = "dev" },
	{ "<leader>=p", toggle, mode = "n", desc = "Profile: start / stop and export" },
})
