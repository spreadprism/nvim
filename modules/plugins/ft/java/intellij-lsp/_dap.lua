-- nvim-dap adapter for java / kotlin, through the IntelliJ language server (./_lsp.lua): the
-- server is the debug adapter. `start_debug_server` (an LSP `workspace/executeCommand` on the
-- project's client) opens a DAP server on a free localhost port; nvim-dap connects to it. The
-- launch names a main class and its source file, the server does the rest: it builds the module
-- with its build tool (maven / gradle / ...), resolves the class path and JDK, and runs the JVM
-- under JDWP. Build and program output arrive as DAP `output` events.
--
-- Launch fields (`dap.config("java", { ... })` in a `.nvim.lua`, or a `dap.run`):
--   mainClass  fully qualified class to run; default: the current buffer's (see `main_class`)
--   file       its source file, picks the module; default: the current buffer
--   tool       "java" (default): the module's tool builds, then the plain JVM runs it. A Gradle
--              debug launch through Gradle itself (`ideRun`) ends the session on disconnect and
--              loses the program's output (server 271.2085.0)
--   noDebug    true: run without the debugger (no JDWP, breakpoints ignored)

-- The DAP `initialize` request's adapterID: the server rejects any other (nvim-dap's default is
-- "nvim-dap").
local ADAPTER_ID = "intellij_jvm"

-- nvim-dap warns "Debug adapter didn't respond" after this long, timed from `initialize` to the
-- `launch` reply, which only comes once the build is done and the program started: longer than
-- any build (the warning is a hit-enter prompt that blocks every DAP message).
local INITIALIZE_TIMEOUT = 60 * 60

---@param path string
---@param dir string
local function contains(dir, path)
	return path == dir or vim.startswith(path, dir .. "/")
end

-- The IntelliJ client whose project holds `path` (the deepest root), else the only one running.
---@param path string?
---@return vim.lsp.Client?
local function client_for(path)
	local clients = vim.lsp.get_clients({ name = "intellij" })
	local best
	for _, client in ipairs(clients) do
		local root = client.config.root_dir
		if path and root and contains(root, path) and (not best or #root > #best.config.root_dir) then
			best = client
		end
	end
	return best or (#clients == 1 and clients[1]) or nil
end

-- The class a source file's `main` runs from: `<package>.<File>` for java (the public class is
-- named after its file), `<package>.<File>Kt` for kotlin (a top-level `main`; a `main` in a class
-- or `object` needs `mainClass`). The text of a loaded buffer, else the file on disk.
---@param path string
---@return string?
local function main_class(path)
	local ext = path:match("%.(%w+)$")
	if ext ~= "java" and ext ~= "kt" then
		return nil
	end
	local class = vim.fn.fnamemodify(path, ":t:r") .. (ext == "kt" and "Kt" or "")
	local bufnr = vim.fn.bufnr(path)
	local lines = bufnr ~= -1 and vim.api.nvim_buf_is_loaded(bufnr) and vim.api.nvim_buf_get_lines(bufnr, 0, 200, false)
		or (vim.uv.fs_stat(path) and vim.fn.readfile(path, "", 200))
		or {}
	for _, line in ipairs(lines) do
		local package = line:match("^%s*package%s+([%w_.]+)")
		if package then
			return package .. "." .. class
		end
	end
	return class
end

---@param callback fun(adapter: dap.Adapter)
---@param config dap.Configuration
return function(callback, config)
	local file = config.file or vim.api.nvim_buf_get_name(0)
	local client = client_for(file ~= "" and file or config.cwd or vim.fn.getcwd())
	if not client then
		vim.notify("intellij: no language server running for this launch", vim.log.levels.ERROR, { title = "Java DAP" })
		return
	end

	-- the launch as the server takes it, defaults filled in from the current buffer
	local launch = vim.tbl_extend("force", {
		request = "launch",
		file = file ~= "" and file or nil,
		mainClass = file ~= "" and main_class(file) or nil,
		tool = "java",
		noDebug = false,
		-- the server streams the output as `output` events either way; any other console makes
		-- nvim-dap open a terminal that stays empty
		console = "internalConsole",
	}, config)
	if not launch.mainClass then
		vim.notify("intellij: no main class to launch (set `mainClass`)", vim.log.levels.ERROR, { title = "Java DAP" })
		return
	end

	client:request("workspace/executeCommand", {
		command = "start_debug_server",
		arguments = { vim.uri_from_fname(client.config.root_dir) },
	}, function(err, port)
		if err or not port then
			vim.notify(
				"intellij: the debug server did not start: " .. tostring(err and err.message or "no port"),
				vim.log.levels.ERROR,
				{ title = "Java DAP" }
			)
			return
		end
		callback({
			type = "server",
			host = "127.0.0.1",
			port = port,
			id = ADAPTER_ID,
			options = { initialize_timeout_sec = INITIALIZE_TIMEOUT },
			enrich_config = function(_, on_config)
				on_config(launch)
			end,
		})
	end)
end
