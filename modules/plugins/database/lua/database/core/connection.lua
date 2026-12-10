local config = require("database.config")

local M = {}

--- A connection is known to the UI by its `url`: the key of every cache and
--- what a workbench is pinned to. For a connection declared with fields
--- (`db.connection("postgres", { ... })`) that url is a label,
--- `postgres://<name>`: the settings themselves are in `params` and reach the
--- engine as they are, so a password never has to survive being put in a URL.

---@param url string
---@return string type Database type (postgres, mysql, sqlite, redis, unknown)
function M.parse_type(url)
	if url:match("^postgres") or url:match("^postgresql") then
		return "postgres"
	elseif url:match("^mysql") or url:match("^mariadb") then
		return "mysql"
	elseif url:match("^sqlite") then
		return "sqlite"
	elseif url:match("^rediss?:") or url:match("^valkey") then
		return "redis"
	else
		return "unknown"
	end
end

---@param url string
---@return string Resolved URL (an `$ENV_VAR` is expanded)
function M.resolve_url(url)
	if url:match("^%$") then
		local env_var = url:sub(2)
		local resolved = os.getenv(env_var)
		if resolved then
			return resolved
		end
		vim.notify("[database] Environment variable not found: " .. env_var, vim.log.levels.ERROR)
		return url
	end
	return url
end

---@param name string
---@return Database.Connection|nil
function M.get_connection_by_name(name)
	local connections = config.get().connections
	for _, conn in ipairs(connections) do
		if conn.name == name then
			return conn
		end
	end
	return nil
end

---@param name string
---@return string|nil
function M.get_resolved_url_by_name(name)
	local conn = M.get_connection_by_name(name)
	if not conn then
		return nil
	end
	return M.resolve_url(conn.url)
end

---@param url string a resolved url
---@return Database.Connection|nil
function M.get_connection_by_url(url)
	for _, conn in ipairs(config.get().connections) do
		if M.resolve_url(conn.url) == url then
			return conn
		end
	end
	return nil
end

--- What the engine opens a session with.
---@param url string a resolved url
---@return table params
function M.params(url)
	local conn = M.get_connection_by_url(url)
	if conn and conn.params then
		return conn.params
	end
	-- declared with a real URL: the engine parses it
	return { type = M.parse_type(url), url = url }
end

---@return Database.Connection[]
function M.list_connections()
	return config.get().connections
end

return M
