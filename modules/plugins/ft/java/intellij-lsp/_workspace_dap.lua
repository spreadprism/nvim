---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field
-- (this file is also loaded as its own store copy, a lazydev library: every definition twice)
-- Workspace debug configurations of type `java` (also `kotlin`, `intellij_jvm`:
-- `dap.config("java", ...)` in a `.nvim.lua`, plugins/debugging/dap/_workspace.lua), run by the
-- IntelliJ server (./_dap.lua: it builds the module, then runs the main class under the debugger).
-- `file` is resolved against the workspace root; `mainClass` defaults to the one of `file`, and
-- without either, both come from the buffer current when the session starts. `noDebug = true`
-- runs without the debugger.
-- The class below is what `dap.config("java", ...)` completes in a `.nvim.lua`
-- (`workspace.dap.types.java`, ./default.nix).

---@class dap.JavaConfiguration : workspace.dap.Config
---@field mainClass? string fully qualified class to run (kotlin top-level `main`: `<package>.<File>Kt`); default: the one of `file`
---@field file? string its source file, relative to the workspace root: picks the module to build; default: the current buffer
---@field tool? "java"|"maven"|"gradle"|"bazel" what runs it after the build, default "java" (the plain JVM: a gradle debug launch through gradle loses the session on disconnect)
---@field noDebug? boolean run without the debugger (no JDWP, breakpoints ignored), default false

---@param config dap.JavaConfiguration
---@param root string workspace root
---@return dap.Configuration|dap.Configuration[]
return function(config, root)
	config = vim.tbl_extend("force", { tool = "java", noDebug = false, console = "internalConsole" }, config)
	if config.file then
		local file = vim.fs.normalize(vim.fs.joinpath(root, config.file))
		if vim.startswith(config.file, "/") or vim.startswith(config.file, "~") then
			file = vim.fs.normalize(config.file)
		end
		if not vim.uv.fs_stat(file) then
			vim.notify(
				("dap.config: %s: no file %s"):format(config.name, vim.fn.fnamemodify(file, ":~")),
				vim.log.levels.ERROR,
				{ title = "Java DAP" }
			)
			return {}
		end
		config.file = file
	end
	return config
end
