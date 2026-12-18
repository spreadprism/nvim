-- `lsp/intellij.lua`: JetBrains' IntelliJ language server (java / kotlin), the way intellij-lsp.nvim
-- talks to it, without the plugin. Paths, region and license file come from nix (./default.nix,
-- `nixInfo.info.intellij_lsp`).
local info = nixInfo({}, "info", "intellij_lsp")

-- [[ launch ]]

-- The server refuses to start (exit 11) without `--eula <hash>`: the first 16 hex digits of the
-- SHA-256 of the bundle's EULA.txt. Passing it is accepting the EULA.
local function eula_hash()
	local file = io.open(info.server .. "/EULA.txt", "rb")
	if not file then
		return nil
	end
	local contents = file:read("*a")
	file:close()
	return vim.fn.sha256(contents):sub(1, 16)
end

-- The license key, read from its file (a sops secret: never in the store); nil without one.
local warned = false
local function license_token()
	if not info.license_token_file then
		return nil
	end
	local ok, lines = pcall(vim.fn.readfile, info.license_token_file, "", 1)
	local token = ok and lines[1] and vim.trim(lines[1]) or ""
	if token == "" then
		if not warned then
			warned = true
			vim.notify(("intellij: no license key in %s"):format(info.license_token_file), vim.log.levels.WARN)
		end
		return nil
	end
	return token
end

-- The server's environment: the consent answers (region; data sharing unset = "none") and the
-- license key.
local function env()
	return { INTELLIJ_REGION = info.region, INTELLIJ_SERVER_LICENSE = license_token() }
end

-- [[ license ]]
-- Without a key: the server's own licensing requests (`jetbrains/licensing/*`, what the plugin's
-- activation float sends). A license already in the machine's store (trial, activation, sign-in:
-- shared by every server) is kept; else the server looks for one (license server in
-- JETBRAINS_LICENSE_SERVER, Toolbox login, product key file); else the anonymous 30-day trial.
-- Starting it again after it ended hands back the same, ended trial: then a subscription is needed.

local function licensing(client, name, callback)
	client:request("jetbrains/licensing/" .. name, vim.empty_dict(), function(err, result)
		callback(not err and type(result) == "table" and result or nil, err)
	end)
end

local function ensure_license(client)
	if vim.tbl_get(client.server_capabilities or {}, "experimental", "licensing") ~= true then
		return
	end
	licensing(client, "state/get", function(state)
		if not state or (state.activeLicense ~= nil and state.activeLicense ~= vim.NIL) then
			return
		end
		licensing(client, "discovery/autoActivate", function(found)
			if found and found.activated == true then
				return
			end
			licensing(client, "trial/startAnonymous", function(trial, err)
				if trial and trial.isSuccess == true then
					vim.notify("intellij: 30-day trial started", vim.log.levels.INFO)
				else
					local reason = trial and trial.errorMessage ~= vim.NIL and trial.errorMessage
						or err and err.message
						or ""
					vim.notify("intellij: no license, and the trial did not start. " .. reason, vim.log.levels.WARN)
				end
			end)
		end)
	end)
end

-- [[ root ]]

local MARKERS = {
	"pom.xml",
	"build.gradle",
	"build.gradle.kts",
	"settings.gradle",
	"settings.gradle.kts",
	"MODULE.bazel",
	".git",
}

local function has_any(dir, names)
	for _, name in ipairs(names) do
		if vim.uv.fs_stat(dir .. "/" .. name) then
			return true
		end
	end
	return false
end

-- directories `dir/pom.xml` lists as `<module>` / `<subproject>` (comments stripped)
local function pom_modules(dir)
	local modules = {}
	local fd = io.open(dir .. "/pom.xml", "r")
	if not fd then
		return modules
	end
	local text = fd:read("*a"):gsub("<!%-%-.-%-%->", "")
	fd:close()
	for _, tag in ipairs({ "module", "subproject" }) do
		for entry in text:gmatch("<" .. tag .. ">%s*(.-)%s*</" .. tag .. ">") do
			local path = vim.fs.normalize(dir .. "/" .. entry)
			modules[path:match("%.xml$") and vim.fs.dirname(path) or path] = true
		end
	end
	return modules
end

-- The nearest build file is often one module of a larger build, which cannot resolve its siblings
-- imported alone: widen to the build's root. Gradle: the nearest settings.gradle(.kts) (not above
-- ~). Maven: climb while the parent's pom.xml lists the current root as a module.
local function build_root(dir)
	if has_any(dir, { "settings.gradle", "settings.gradle.kts" }) then
		return dir
	end
	if vim.uv.fs_stat(dir .. "/pom.xml") then
		local root = dir
		for parent in vim.fs.parents(dir) do
			if pom_modules(parent)[root] then
				root = parent
			end
		end
		return root
	end
	if has_any(dir, { "build.gradle", "build.gradle.kts" }) then
		local settings = vim.fs.find(
			{ "settings.gradle", "settings.gradle.kts" },
			{ path = dir, upward = true, type = "file", stop = vim.uv.os_homedir() }
		)[1]
		return settings and vim.fs.dirname(settings) or dir
	end
	return dir
end

-- [[ document versions ]]
-- The server ignores the version on `didChange` and counts its own (didOpen's version, +1 per
-- didChange), then stamps its edits (rename, code actions) with that counter. Neovim sends
-- b:changedtick, so after the first edit every server edit is rejected as stale. The ticks sent
-- are recorded per server count, and the versions in its edits translated back.

local KEEP = 512
local ledgers = {} ---@type table<integer, table<string, { latest: integer, oldest: integer, ticks: table<integer, integer>, sent: table<integer, true> }>>

local function record(id, method, params)
	local td = params and params.textDocument
	if not td or type(td.uri) ~= "string" then
		return
	end
	if method == "textDocument/didOpen" then
		local v = type(td.version) == "number" and td.version or 0
		ledgers[id] = ledgers[id] or {}
		ledgers[id][td.uri] = { latest = v, oldest = v, ticks = { [v] = v }, sent = { [v] = true } }
	elseif method == "textDocument/didChange" then
		local l = ledgers[id] and ledgers[id][td.uri]
		if not l or type(td.version) ~= "number" then
			return
		end
		l.latest = l.latest + 1
		l.ticks[l.latest] = td.version
		l.sent[td.version] = true
		while l.latest - l.oldest >= KEEP do
			l.sent[l.ticks[l.oldest]] = nil
			l.ticks[l.oldest] = nil
			l.oldest = l.oldest + 1
		end
	elseif method == "textDocument/didClose" and ledgers[id] then
		ledgers[id][td.uri] = nil
	end
end

-- 0 = not checked by neovim (nil / vim.NIL break one version or another)
local function translate(id, uri, version)
	if type(version) ~= "number" then
		return 0
	end
	local l = ledgers[id] and ledgers[id][uri]
	if version <= 0 or not l then
		return version
	end
	if l.ticks[version] then
		return l.ticks[version]
	elseif l.sent[version] then
		return version
	elseif version < l.oldest then
		return l.ticks[l.oldest] -- stale: fails the check
	end
	return 0
end

local function fix_edit(id, edit)
	if type(edit) ~= "table" or type(edit.documentChanges) ~= "table" then
		return
	end
	for _, change in ipairs(edit.documentChanges) do
		local td = not change.kind and change.textDocument
		if td and type(td.uri) == "string" then
			td.version = translate(id, td.uri, td.version)
		end
	end
end

local FIXED = {
	["textDocument/rename"] = function(id, r)
		fix_edit(id, r)
	end,
	["workspace/willRenameFiles"] = function(id, r)
		fix_edit(id, r)
	end,
	["codeAction/resolve"] = function(id, r)
		fix_edit(id, r.edit)
	end,
	["textDocument/codeAction"] = function(id, r)
		for _, action in ipairs(r) do
			if type(action) == "table" then
				fix_edit(id, action.edit)
			end
		end
	end,
}

-- wraps the client instance's notify (ledger) and request (results); every caller in neovim,
-- vim.lsp.buf.* included, goes through them
local function install_versions(client)
	local notify, request = client.notify, client.request
	client.notify = function(self, method, params, ...)
		record(self.id, method, params)
		return notify(self, method, params, ...)
	end
	client.request = function(self, method, params, handler, ...)
		local fix = FIXED[method]
		local h = handler or (self.handlers and self.handlers[method]) or vim.lsp.handlers[method]
		if not fix or not h then
			return request(self, method, params, handler, ...)
		end
		return request(self, method, params, function(err, result, ...)
			if type(result) == "table" then
				fix(self.id, result)
			end
			return h(err, result, ...)
		end, ...)
	end
end

-- [[ config ]]

---@type vim.lsp.Config
return {
	filetypes = { "java", "kotlin" },

	-- not for URI buffers (diffview / fugitive revisions, jar: / jrt:): no file for the server to
	-- open, and walked up as a path they end at "." (`initialize` fails on `file://.`)
	root_dir = function(bufnr, on_dir)
		local name = vim.api.nvim_buf_get_name(bufnr)
		if vim.bo[bufnr].buftype ~= "" or name:match("^%a[%w+.-]+:") then
			return
		end
		local root = vim.fs.root(bufnr, MARKERS)
		if root then
			on_dir(build_root(vim.fs.normalize(root)))
		end
	end,

	-- lsp-router: one server per project shared by every nvim (the server locks its index), started
	-- by the router with what follows `--`
	cmd = function(dispatchers, config)
		local root = config.root_dir --[[@as string]]
		local system = vim.fs.joinpath(vim.fn.stdpath("cache"), "intellij-lsp", vim.fn.sha256(root):sub(1, 16))
		local argv = {
			info.server .. "/bin/lsp-router",
			"--server-launcher",
			info.server .. "/bin/intellij-server",
			"--workspace-id",
			root,
			"--system-path",
			system,
			"--",
		}
		local hash = eula_hash()
		if hash then
			vim.list_extend(argv, { "--eula", hash })
		end
		return vim.lsp.rpc.start(argv, dispatchers, {
			cwd = config.cmd_cwd,
			env = vim.tbl_extend("force", config.cmd_env or {}, env()),
			detached = config.detached,
		})
	end,

	-- every option has a server default; buildTools absent = auto-detect the importer
	init_options = {
		defaultSdk = info.default_sdk,
		runMainCodeLens = false,
		runTestCodeLens = false,
	},

	-- answered over `workspace/configuration`: java emits no inlay hint unless its option is `true`
	-- here. Nested section (`jetbrains` -> `java`), flat option ids below it.
	settings = {
		jetbrains = {
			java = {
				["hints.collapse complex types"] = true,
				["hints.settings.method parameter"] = true,
				["hints.types.local variable"] = true,
				["settings.types.lambda parameter"] = true,
				["hints.types.call chain"] = true,
			},
			kotlin = {
				["hints.settings.types.property"] = true,
				["hints.settings.types.variable"] = true,
				["hints.type.function.return"] = true,
				["hints.type.function.parameter"] = true,
				["hints.settings.lambda.return"] = true,
				["hints.lambda.receivers.parameters"] = true,
				["hints.settings.value.ranges"] = true,
				["hints.value.kotlin.time"] = true,
				["hints.parameters"] = true,
				["hints.parameters.compiled"] = true,
				["hints.call.chains"] = false,
				["hints.parameters.excluded"] = false,
			},
		},
	},

	handlers = {
		-- server -> client edits: same version translation; its label (`Update file:///...`) is longer
		-- than the message area (hit-enter prompt)
		["workspace/applyEdit"] = function(err, params, ctx, config)
			if params then
				params.label = nil
				fix_edit(ctx.client_id, params.edit)
			end
			return vim.lsp.handlers["workspace/applyEdit"](err, params, ctx, config)
		end,
		["intellij/ready-for-test"] = function()
			vim.notify("intellij: indexing complete", vim.log.levels.INFO)
		end,
	},

	on_init = function(client)
		-- the server pushes diagnostics to a client without `workspace/diagnostic/refresh` and still
		-- advertises pull: keep one source
		local caps = client.capabilities
		if
			vim.tbl_get(caps, "workspace", "diagnostics", "refreshSupport") ~= true
			and vim.tbl_get(caps, "textDocument", "publishDiagnostics") ~= nil
		then
			client.server_capabilities.diagnosticProvider = nil
		end
		install_versions(client)
		if not license_token() then
			ensure_license(client)
		end
	end,

	on_exit = function(code, _, client_id)
		ledgers[client_id] = nil
		local reason = ({
			[7] = "the license check refused this build",
			[11] = "the EULA was not accepted",
			[12] = "the bundle's EULA.txt is missing or modified",
		})[code]
		if reason then
			vim.schedule(function()
				vim.notify(("intellij: server exited (%d): %s"):format(code, reason), vim.log.levels.ERROR)
			end)
		end
	end,
}
