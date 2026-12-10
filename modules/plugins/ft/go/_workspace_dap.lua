---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field
-- (this file is also loaded as its own store copy, a lazydev library: every definition twice)
-- Workspace debug configurations of type `go` (`dap.config("go", ...)` in a `.nvim.lua`,
-- plugins/debugging/dap/_workspace.lua): delve's defaults, and a `program` that is a main
-- package (its directory or one of its files) is built first by an overseer task
-- (`preLaunchTask`), into `<root>/dist/<profile>/<package>`, then debugged as a binary.
-- `profile` (default "dev") only names that output directory.
-- The class below is what `dap.config("go", ...)` completes in a `.nvim.lua`
-- (`workspace.dap.types.go`, ./default.nix).

---@class dap.GoConfiguration : workspace.dap.Config
---@field program string a main package (its directory or one of its files): built first into `<root>/dist/<profile>/<package>`; or a built binary
---@field mode? "exec"|"debug"|"test"|"remote" default "exec"
---@field outputMode? "remote"
---@field profile? string name of the `dist/` subdirectory, default "dev"
---@field host? string `mode = "remote"`, `request = "attach"`
---@field port? string|integer `mode = "remote"`, `request = "attach"`

--- Whether `path` is a go source file declaring `package main`.
---@param path string
---@return boolean
local function is_main_file(path)
	if not path:match("%.go$") or path:match("_test%.go$") then
		return false
	end
	local fd = io.open(path, "r")
	if not fd then
		return false
	end
	local in_block_comment = false
	local found = false
	for line in fd:lines() do
		if in_block_comment then
			local _, stop = line:find("%*/")
			if stop then
				in_block_comment = false
				line = line:sub(stop + 1)
			else
				line = ""
			end
		end
		line = line:gsub("//.*$", "")
		if line:find("/%*") then
			in_block_comment = true
			line = line:gsub("/%*.*$", "")
		end
		if line:match("^%s*package%s+main%s*$") then
			found = true
			break
		end
		-- the package clause is the first statement of a file
		if line:match("^%s*package%s+[%w_]+") then
			break
		end
	end
	fd:close()
	return found
end

--- The directory of the main package `program` points at, nil when it is something else
--- (an already built binary).
---@param program string
---@return string?
local function main_package_dir(program)
	local stat = vim.uv.fs_stat(program)
	if not stat then
		return nil
	end
	if stat.type == "file" then
		return is_main_file(program) and vim.fs.dirname(program) or nil
	end
	if stat.type ~= "directory" then
		return nil
	end
	for name, type in vim.fs.dir(program) do
		if type == "file" and is_main_file(vim.fs.joinpath(program, name)) then
			return program
		end
	end
	return nil
end

---@param config dap.GoConfiguration
---@param root string workspace root
---@return dap.Configuration|dap.Configuration[]
return function(config, root)
	if config.program == nil or config.program == "" then
		vim.notify(
			("dap.config: no `program` for %s"):format(config.name or "a go configuration"),
			vim.log.levels.ERROR,
			{ title = "Go DAP" }
		)
		return {}
	end
	config = vim.tbl_deep_extend("force", { mode = "exec", outputMode = "remote", profile = "dev" }, config)
	local profile = config.profile
	config.profile = nil

	local input = vim.fs.abspath(config.program)
	local package_dir = main_package_dir(input)
	if not package_dir then
		return config
	end
	if config.preLaunchTask ~= nil and config.preLaunchTask ~= "" then
		vim.notify(
			("dap.config: %s points at the go main package %q and already has the preLaunchTask %q.\n"):format(
				config.name or "configuration",
				vim.fn.fnamemodify(input, ":~:."),
				config.preLaunchTask
			) .. "Point `program` at a built binary, or drop the preLaunchTask.",
			vim.log.levels.ERROR,
			{ title = "Go DAP" }
		)
		return config
	end

	local output = vim.fs.joinpath(root, "dist", profile, vim.fs.basename(package_dir))
	local task = "build(" .. input .. ")"
	require("overseer").register_template({
		name = task,
		hide = true,
		builder = function()
			return {
				-- the whole main package, not the single file
				cmd = { "go", "build", "-o", output, package_dir },
				cwd = root,
			}
		end,
	})
	config.program = output
	config.mode = "exec"
	config.preLaunchTask = task
	return config
end
