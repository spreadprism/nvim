local schema = require("database.core.schema")
local connection = require("database.core.connection")

local M = {}

-- Track loading state
M.is_loading_flag = false

---@return boolean
function M.is_loading()
	return M.is_loading_flag
end

--- Returns cached table names ONLY (never triggers DB query)
---@param url? string
---@return string[]
function M.get_table_names_cached(url)
	local target_url = url
	if not target_url then
		return {}
	end
	return schema.get_cached_table_names(target_url)
end

--- Returns cached columns ONLY (never triggers DB query)
---@param url? string
---@return Database.Column[]
function M.get_all_columns_cached(url)
	local target_url = url
	if not target_url then
		return {}
	end
	return schema.get_cached_columns(target_url)
end

--- Pre-warm cache by loading all tables and columns asynchronously
---@param callback? fun() Called when warmup is complete
---@param url? string
function M.warmup(callback, url)
	if M.is_loading_flag then
		return
	end

	local target_url = url
	if not target_url then
		return
	end

	M.is_loading_flag = true

	-- Load schemas first (async)
	schema.get_schemas_async(target_url, function(schemas, err)
		if err or #schemas == 0 then
			-- Warmup runs on connect, so a silent failure here is exactly the
			-- "empty sidebar and no explanation" case.
			if err then
				vim.notify("[database] Schema cache warmup failed: " .. tostring(err), vim.log.levels.ERROR)
			end
			M.is_loading_flag = false
			if callback then
				callback()
			end
			return
		end

		-- Track pending schema loads
		local pending = 0
		local total = #schemas

		if total == 0 then
			M.is_loading_flag = false
			if callback then
				callback()
			end
			return
		end

		-- Load tables for each schema (async)
		for _, sch in ipairs(schemas) do
			schema.get_tables_async(target_url, sch.name, function(_, _)
				pending = pending + 1

				-- Check if all schemas are loaded
				if pending >= total then
					M.is_loading_flag = false
					if callback then
						callback()
					end
				end
			end)
		end
	end)
end

function M.invalidate()
	schema.clear_cache()
end

return M
