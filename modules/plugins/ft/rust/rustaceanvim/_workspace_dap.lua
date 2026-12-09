-- Workspace debug configurations of type `rust` (`dap.config("rust", ...)` in a `.nvim.lua`,
-- plugins/debugging/dap/_workspace.lua): the cargo package `pack` (default: the name of the
-- workspace root) is built first by an overseer task (`preLaunchTask`: `cargo build -p <pack>`,
-- `--release` with `profile = "release"`), then `target/<profile>/<pack>` is debugged.
---@param config dap.Configuration
---@param root string workspace root
---@return dap.Configuration|dap.Configuration[]
return function(config, root)
	config = vim.tbl_deep_extend(
		"force",
		{ pack = vim.fs.basename(root), profile = "debug", console = "internalConsole" },
		config
	)
	local pack, profile = config.pack, config.profile
	config.pack, config.profile = nil, nil

	local metadata = vim.system({ "cargo", "metadata", "--format-version", "1", "--no-deps" }, {
		cwd = root,
		text = true,
	})
		:wait()
	local ok, decoded = pcall(vim.json.decode, metadata.stdout or "")
	local known = false
	for _, package in ipairs(ok and decoded.packages or {}) do
		known = known or package.name == pack
	end
	if not known then
		vim.notify(
			("dap.config: no cargo package %q in %s"):format(pack, vim.fn.fnamemodify(root, ":~")),
			vim.log.levels.ERROR,
			{ title = "Rust DAP" }
		)
		return {}
	end

	local command = { "cargo", "build", "-p", pack }
	if profile == "release" then
		command[#command + 1] = "--release"
	end
	local task = "build(" .. pack .. ")"
	require("overseer").register_template({
		name = task,
		hide = true,
		builder = function()
			return { cmd = command, cwd = root }
		end,
	})
	config.program = vim.fs.joinpath(root, "target", profile, pack)
	config.preLaunchTask = task
	return config
end
