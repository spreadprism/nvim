if vim.g.loaded_database then
	return
end
vim.g.loaded_database = true

--- Subcommands win over connection names of the same spelling.
local RESERVED = {
	list = true,
	query = true,
	q = true,
	debug = true,
}

---@return string[]
local function connection_names()
	local database = require("database")
	return vim.tbl_map(function(conn)
		return conn.name
	end, database.core.connection.list_connections())
end

vim.api.nvim_create_user_command("Database", function(opts)
	local database = require("database")
	local args = opts.fargs

	if #args == 0 then
		database.open()
		return
	end

	local subcmd = args[1]

	if not RESERVED[subcmd] then
		-- Anything that is not a subcommand is a connection name.
		database.open(subcmd)
		return
	end

	if subcmd == "list" then
		database.list_connections()
		return
	end

	-- `:Database debug [runs]` caps how many executions the dump shows.
	if subcmd == "debug" then
		database.debug({ runs = tonumber(args[2]) })
		return
	end

	local query = table.concat(vim.list_slice(args, 2), " ")
	if query == "" then
		vim.notify("[database] Usage: :Database query <sql>", vim.log.levels.WARN)
		return
	end

	database.execute(query)
end, {
	nargs = "*",
	complete = function(arg_lead, cmd_line, _)
		local args = vim.split(cmd_line, "%s+")

		if #args <= 2 then
			local candidates = { "list", "query", "debug" }
			vim.list_extend(candidates, connection_names())

			return vim.tbl_filter(function(s)
				return s:match("^" .. vim.pesc(arg_lead))
			end, candidates)
		end

		return {}
	end,
	desc = "Database client for Neovim",
})

vim.api.nvim_create_user_command("DatabaseClose", function(opts)
	require("database").close(opts.fargs[1])
end, {
	nargs = "?",
	complete = function(arg_lead)
		local open = require("database").ui.workbench.open_names()
		return vim.tbl_filter(function(s)
			return s:match("^" .. vim.pesc(arg_lead))
		end, open)
	end,
	desc = "Close a Database workbench",
})

vim.api.nvim_create_user_command("DatabaseRestore", function()
	require("database").restore()
end, {
	desc = "Restore the Database workbench layout",
})
