local executor = require("database.core.executor")
local connection = require("database.core.connection")
local config = require("database.config")

--- What a database contains: schemas, their tables and views, their columns.
---
--- Asked through the executor's second channel, so the tree never waits for a
--- running query, and cached per connection url until refreshed.
local M = {}

-- In-memory cache for schema data
local cache = {
	by_url = {},
}

---@param url string
---@return table
local function get_url_cache(url)
	if not cache.by_url[url] then
		cache.by_url[url] = {
			schemas = nil,
			tables = {},
			columns = {},
		}
	end
	return cache.by_url[url]
end

--- Surface a failure instead of caching it as an empty list. Without this the
--- sidebar just stays empty and the user is told nothing.
---@param err string
---@param what string
local function report(err, what)
	local first_line = vim.split(vim.trim(tostring(err)), "\n")[1] or tostring(err)
	vim.notify(("[database] Failed to %s: %s"):format(what, first_line), vim.log.levels.ERROR)
end

---@param value string
---@return string a single-quoted SQL string
local function quote(value)
	return "'" .. tostring(value):gsub("'", "''") .. "'"
end

--- Clear cache (call when connection changes)
---@param url? string
function M.clear_cache(url)
	if url then
		cache.by_url[url] = nil
		return
	end
	cache.by_url = {}
end

--- Get cached table names only (NO DB queries, for completion)
---@param url string
---@return string[]
function M.get_cached_table_names(url)
	local url_cache = cache.by_url[url]
	if not url_cache then
		return {}
	end

	local names = {}
	local seen = {}
	for _, tables in pairs(url_cache.tables) do
		for _, tbl in ipairs(tables) do
			if not seen[tbl.name] then
				seen[tbl.name] = true
				table.insert(names, tbl.name)
			end
		end
	end
	return names
end

--- Get cached columns only (NO DB queries, for completion)
---@param url string
---@return Database.Column[]
function M.get_cached_columns(url)
	local url_cache = cache.by_url[url]
	if not url_cache then
		return {}
	end

	local all = {}
	local seen = {}
	for _, columns in pairs(url_cache.columns) do
		for _, col in ipairs(columns) do
			if not seen[col.name] then
				seen[col.name] = true
				table.insert(all, col)
			end
		end
	end
	return all
end

--- Check if cache has data
---@param url string
---@return boolean
function M.has_cache(url)
	local url_cache = cache.by_url[url]
	return url_cache ~= nil and url_cache.schemas ~= nil
end

--- See lua/database/types.lua for type definitions (Database.Schema, Database.Table, Database.Column)

-- ============================================
-- Queries, and what their rows mean
-- ============================================

--- A cell as a string ("" for NULL).
---@param cell any
---@return string
local function text(cell)
	if cell == nil or cell == vim.NIL then
		return ""
	end
	return tostring(cell)
end

---@param url string
---@return string|nil query nil when the answer needs no query
---@return Database.Schema[]|nil fixed the answer, when it needs none
local function schemas_query(url)
	local db_type = connection.parse_type(url)

	if db_type == "postgres" then
		local exclude_list = "'pg_toast', 'pg_temp_1', 'pg_toast_temp_1'"
		if not config.get().sidebar.show_system_schemas then
			exclude_list = exclude_list .. ", 'information_schema', 'pg_catalog'"
		end
		return string.format(
			[[
      SELECT schema_name,
             (SELECT COUNT(*) FROM information_schema.tables t WHERE t.table_schema = s.schema_name) as table_count
      FROM information_schema.schemata s
      WHERE schema_name NOT IN (%s)
      ORDER BY
        CASE WHEN schema_name = 'public' THEN 0 ELSE 1 END,
        schema_name
    ]],
			exclude_list
		)
	elseif db_type == "mysql" then
		return [[
      SELECT schema_name,
             (SELECT COUNT(*) FROM information_schema.tables t WHERE t.table_schema = s.schema_name) as table_count
      FROM information_schema.schemata s
      WHERE schema_name = DATABASE()
    ]]
	elseif db_type == "sqlite" then
		-- SQLite doesn't have schemas, return a fake "main" schema
		return nil, { { name = "main", table_count = 0 } }
	end

	return nil, {}
end

---@param results table[]
---@return Database.Schema[]
local function to_schemas(results)
	local schemas = {}
	for _, row in ipairs(results[#results].rows or {}) do
		local name = text(row[1])
		if name ~= "" then
			table.insert(schemas, { name = name, table_count = tonumber(text(row[2])) or 0 })
		end
	end
	return schemas
end

---@param url string
---@param schema_name string
---@return string|nil
local function tables_query(url, schema_name)
	local db_type = connection.parse_type(url)

	if db_type == "postgres" then
		return string.format(
			[[
      SELECT table_name, table_type
      FROM information_schema.tables
      WHERE table_schema = %s
      ORDER BY table_type, table_name
    ]],
			quote(schema_name)
		)
	elseif db_type == "mysql" then
		return [[
      SELECT table_name, table_type
      FROM information_schema.tables
      WHERE table_schema = DATABASE()
      ORDER BY table_type, table_name
    ]]
	elseif db_type == "sqlite" then
		return [[
      SELECT name as table_name, type as table_type
      FROM sqlite_master
      WHERE type IN ('table', 'view') AND name NOT LIKE 'sqlite\_%' ESCAPE '\'
      ORDER BY type, name
    ]]
	end

	return nil
end

---@param results table[]
---@return Database.Table[]
local function to_tables(results)
	local tables = {}
	for _, row in ipairs(results[#results].rows or {}) do
		local name = text(row[1])
		if name ~= "" then
			-- "BASE TABLE" / "VIEW" (information_schema), "table" / "view" (sqlite)
			local table_type = text(row[2]):upper():match("VIEW") and "view" or "table"
			table.insert(tables, { name = name, type = table_type })
		end
	end
	return tables
end

---@param url string
---@param table_name string
---@param schema_name string|nil
---@return string|nil
local function columns_query(url, table_name, schema_name)
	local db_type = connection.parse_type(url)

	if db_type == "postgres" then
		local schema = quote(schema_name or "public")
		return string.format(
			[[
      SELECT
        c.column_name,
        c.data_type,
        c.is_nullable,
        CASE WHEN pk.column_name IS NOT NULL THEN 'YES' ELSE 'NO' END as is_primary
      FROM information_schema.columns c
      LEFT JOIN (
        SELECT kcu.column_name
        FROM information_schema.table_constraints tc
        JOIN information_schema.key_column_usage kcu
          ON tc.constraint_name = kcu.constraint_name AND tc.table_schema = kcu.table_schema
        WHERE tc.table_name = %s AND tc.table_schema = %s AND tc.constraint_type = 'PRIMARY KEY'
      ) pk ON c.column_name = pk.column_name
      WHERE c.table_name = %s AND c.table_schema = %s
      ORDER BY c.ordinal_position
    ]],
			quote(table_name),
			schema,
			quote(table_name),
			schema
		)
	elseif db_type == "mysql" then
		return string.format(
			[[
      SELECT
        column_name,
        data_type,
        is_nullable,
        CASE WHEN column_key = 'PRI' THEN 'YES' ELSE 'NO' END as is_primary
      FROM information_schema.columns
      WHERE table_name = %s AND table_schema = DATABASE()
      ORDER BY ordinal_position
    ]],
			quote(table_name)
		)
	elseif db_type == "sqlite" then
		return string.format("PRAGMA table_info(%s)", quote(table_name))
	end

	return nil
end

---@param results table[]
---@param db_type string
---@return Database.Column[]
local function to_columns(results, db_type)
	local columns = {}
	for _, row in ipairs(results[#results].rows or {}) do
		if db_type == "sqlite" then
			-- PRAGMA table_info: cid, name, type, notnull, dflt_value, pk
			table.insert(columns, {
				name = text(row[2]),
				data_type = text(row[3]),
				is_nullable = text(row[4]) == "0",
				is_primary = text(row[6]) ~= "0" and text(row[6]) ~= "",
			})
		else
			table.insert(columns, {
				name = text(row[1]),
				data_type = text(row[2]),
				is_nullable = text(row[3]):upper() == "YES",
				is_primary = text(row[4]):upper() == "YES",
			})
		end
	end
	return columns
end

--- Columns are cached per table; the same name in two schemas is two tables.
---@param table_name string
---@param schema_name string|nil
---@return string
local function columns_key(table_name, schema_name)
	if schema_name and schema_name ~= "" and schema_name ~= "public" and schema_name ~= "main" then
		return schema_name .. "." .. table_name
	end
	return table_name
end

-- ============================================
-- Waited for (a redraw that cannot do without the answer)
-- ============================================

---@param url string
---@return Database.Schema[]
function M.get_schemas(url)
	local url_cache = get_url_cache(url)

	if url_cache.schemas then
		return url_cache.schemas
	end

	local query, fixed = schemas_query(url)
	if not query then
		if fixed and #fixed > 0 then
			url_cache.schemas = fixed
		end
		return fixed or {}
	end

	local results, err = executor.query(url, query)
	if not results then
		report(err, "load schemas")
		return {}
	end

	url_cache.schemas = to_schemas(results)
	return url_cache.schemas
end

---@param url string
---@param schema_name? string
---@return Database.Table[]
function M.get_tables(url, schema_name)
	schema_name = schema_name or "public"
	local url_cache = get_url_cache(url)

	if url_cache.tables[schema_name] then
		return url_cache.tables[schema_name]
	end

	local query = tables_query(url, schema_name)
	if not query then
		return {}
	end

	local results, err = executor.query(url, query)
	if not results then
		report(err, "load tables for " .. schema_name)
		return {}
	end

	url_cache.tables[schema_name] = to_tables(results)
	return url_cache.tables[schema_name]
end

---@param url string
---@param table_name string
---@param schema_name? string
---@return Database.Column[]
function M.get_columns(url, table_name, schema_name)
	local url_cache = get_url_cache(url)
	local key = columns_key(table_name, schema_name)

	if url_cache.columns[key] then
		return url_cache.columns[key]
	end

	local query = columns_query(url, table_name, schema_name)
	if not query then
		return {}
	end

	local results, err = executor.query(url, query)
	if not results then
		report(err, "load columns for " .. table_name)
		return {}
	end

	url_cache.columns[key] = to_columns(results, connection.parse_type(url))
	return url_cache.columns[key]
end

-- ============================================
-- In the background
-- ============================================

---@param url string
---@param callback fun(schemas: Database.Schema[], err: string|nil)
function M.get_schemas_async(url, callback)
	local url_cache = get_url_cache(url)

	if url_cache.schemas then
		vim.schedule(function()
			callback(url_cache.schemas, nil)
		end)
		return
	end

	local query, fixed = schemas_query(url)
	if not query then
		if fixed and #fixed > 0 then
			url_cache.schemas = fixed
		end
		vim.schedule(function()
			callback(fixed or {}, nil)
		end)
		return
	end

	executor.query_async(url, query, function(results, err)
		if not results then
			callback({}, err)
			return
		end
		url_cache.schemas = to_schemas(results)
		callback(url_cache.schemas, nil)
	end)
end

---@param url string
---@param schema_name string
---@param callback fun(tables: Database.Table[], err: string|nil)
function M.get_tables_async(url, schema_name, callback)
	schema_name = schema_name or "public"
	local url_cache = get_url_cache(url)

	if url_cache.tables[schema_name] then
		vim.schedule(function()
			callback(url_cache.tables[schema_name], nil)
		end)
		return
	end

	local query = tables_query(url, schema_name)
	if not query then
		vim.schedule(function()
			callback({}, nil)
		end)
		return
	end

	executor.query_async(url, query, function(results, err)
		if not results then
			callback({}, err)
			return
		end
		url_cache.tables[schema_name] = to_tables(results)
		callback(url_cache.tables[schema_name], nil)
	end)
end

---@param url string
---@param table_name string
---@param callback fun(columns: Database.Column[], err: string|nil)
---@param schema_name? string
function M.get_columns_async(url, table_name, callback, schema_name)
	local url_cache = get_url_cache(url)
	local key = columns_key(table_name, schema_name)

	if url_cache.columns[key] then
		vim.schedule(function()
			callback(url_cache.columns[key], nil)
		end)
		return
	end

	local query = columns_query(url, table_name, schema_name)
	if not query then
		vim.schedule(function()
			callback({}, nil)
		end)
		return
	end

	executor.query_async(url, query, function(results, err)
		if not results then
			callback({}, err)
			return
		end
		url_cache.columns[key] = to_columns(results, connection.parse_type(url))
		callback(url_cache.columns[key], nil)
	end)
end

return M
