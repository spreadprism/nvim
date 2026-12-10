--- Turning values back into SQL text.
---
--- With a CLI subprocess there are no bind parameters, so statements are built
--- by concatenation -- injection by construction. Two things keep that
--- defensible: the user is shown the exact statement and must confirm it, and
--- the write is wrapped so it cannot touch more than one row.
---@class Database.Dialect
local M = {}

---@param db_type string
---@return string
local function quote_char(db_type)
	return db_type == "mysql" and "`" or '"'
end

--- Quote an identifier.
---
--- Always, never conditionally: an unquoted identifier is case-folded (postgres
--- lowercases, mysql may not) and a column named `order` is a syntax error.
--- Escaping is by doubling the quote character.
---@param name string
---@param db_type string
---@return string
function M.identifier(name, db_type)
	local q = quote_char(db_type)

	return q .. tostring(name):gsub(q, q .. q) .. q
end

--- Quote a literal.
---
--- Postgres and SQLite need single quotes doubled and nothing else (postgres
--- with `standard_conforming_strings`, on by default since 9.1). MySQL has
--- backslash escapes active by default, so the backslash must be escaped too.
---@param value any
---@param db_type string
---@return string
function M.literal(value, db_type)
	if value == nil or value == vim.NIL then
		return "NULL"
	end

	local text = tostring(value)

	if db_type == "mysql" then
		text = text:gsub("\\", "\\\\")
	end

	return "'" .. text:gsub("'", "''") .. "'"
end

--- A qualified table reference.
---@param table_name string
---@param schema string|nil
---@param db_type string
---@return string
function M.table_ref(table_name, schema, db_type)
	if schema and schema ~= "" then
		return M.identifier(schema, db_type) .. "." .. M.identifier(table_name, db_type)
	end

	return M.identifier(table_name, db_type)
end

---@class Database.UpdateSpec
---@field table_name string
---@field schema string|nil
---@field sets {column: string, value: any}[]
---@field wheres {column: string, value: any}[]

--- One UPDATE per dirty row, with a multi-column SET.
---@param spec Database.UpdateSpec
---@param db_type string
---@return string
function M.update(spec, db_type)
	local sets = {}
	for _, set in ipairs(spec.sets) do
		table.insert(sets, ("%s = %s"):format(M.identifier(set.column, db_type), M.literal(set.value, db_type)))
	end

	local wheres = {}
	for _, where in ipairs(spec.wheres) do
		-- A primary key cannot be NULL, so `=` is always right here. Were that to
		-- change, this would need `IS NULL`.
		table.insert(wheres, ("%s = %s"):format(M.identifier(where.column, db_type), M.literal(where.value, db_type)))
	end

	return ("UPDATE %s SET %s WHERE %s;"):format(
		M.table_ref(spec.table_name, spec.schema, db_type),
		table.concat(sets, ", "),
		table.concat(wheres, " AND ")
	)
end

---@class Database.DeleteSpec
---@field table_name string
---@field schema string|nil
---@field wheres {column: string, value: any}[]

--- One DELETE per removed row.
---@param spec Database.DeleteSpec
---@param db_type string
---@return string
function M.delete(spec, db_type)
	local wheres = {}
	for _, where in ipairs(spec.wheres) do
		table.insert(wheres, ("%s = %s"):format(M.identifier(where.column, db_type), M.literal(where.value, db_type)))
	end

	return ("DELETE FROM %s WHERE %s;"):format(
		M.table_ref(spec.table_name, spec.schema, db_type),
		table.concat(wheres, " AND ")
	)
end

---@class Database.InsertSpec
---@field table_name string
---@field schema string|nil
---@field sets {column: string, value: any}[] the columns given; the rest get their default

--- One INSERT per new row.
---@param spec Database.InsertSpec
---@param db_type string
---@return string
function M.insert(spec, db_type)
	local target = M.table_ref(spec.table_name, spec.schema, db_type)
	if #spec.sets == 0 then
		-- every column at its default: MySQL has no DEFAULT VALUES
		return db_type == "mysql" and ("INSERT INTO %s () VALUES ();"):format(target)
			or ("INSERT INTO %s DEFAULT VALUES;"):format(target)
	end

	local columns, values = {}, {}
	for _, set in ipairs(spec.sets) do
		table.insert(columns, M.identifier(set.column, db_type))
		table.insert(values, M.literal(set.value, db_type))
	end

	return ("INSERT INTO %s (%s) VALUES (%s);"):format(target, table.concat(columns, ", "), table.concat(values, ", "))
end

--- The same statement as `update` / `delete` build, for the engine: values
--- apart from the text, behind the dialect's placeholders, and the number of
--- rows it has to change. Bound as text, the server converts each value to its
--- column's type, as it does for a quoted literal.
---@param kind "update"|"delete"|"insert"
---@param spec Database.UpdateSpec|Database.DeleteSpec|Database.InsertSpec
---@param db_type string
---@return Database.Statement
function M.prepare(kind, spec, db_type)
	local params = {}

	---@param value any
	---@return string placeholder
	local function bind(value)
		if value == nil then
			value = vim.NIL
		end
		params[#params + 1] = value == vim.NIL and vim.NIL or tostring(value)
		return db_type == "postgres" and ("$" .. #params) or "?"
	end

	---@param pairs_ {column: string, value: any}[]
	---@param joiner string
	---@return string
	local function assignments(pairs_, joiner)
		local parts = {}
		for _, pair in ipairs(pairs_) do
			table.insert(parts, ("%s = %s"):format(M.identifier(pair.column, db_type), bind(pair.value)))
		end
		return table.concat(parts, joiner)
	end

	local target = M.table_ref(spec.table_name, spec.schema, db_type)
	local sql
	if kind == "insert" then
		if #spec.sets == 0 then
			sql = M.insert(spec, db_type):gsub(";$", "")
		else
			local columns, values = {}, {}
			for _, set in ipairs(spec.sets) do
				table.insert(columns, M.identifier(set.column, db_type))
				table.insert(values, bind(set.value))
			end
			sql = ("INSERT INTO %s (%s) VALUES (%s)"):format(target, table.concat(columns, ", "), table.concat(values, ", "))
		end
	elseif kind == "delete" then
		sql = ("DELETE FROM %s WHERE %s"):format(target, assignments(spec.wheres, " AND "))
	else
		-- SET before WHERE: the placeholders are numbered in the order they appear
		local sets = assignments(spec.sets, ", ")
		sql = ("UPDATE %s SET %s WHERE %s"):format(target, sets, assignments(spec.wheres, " AND "))
	end

	return { sql = sql, params = params, expect = 1 }
end

return M
