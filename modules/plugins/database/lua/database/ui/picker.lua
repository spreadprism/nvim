--- Pickers over the workbench's saved queries and query history: snacks.nvim's picker when
--- it is installed, `vim.ui.select` otherwise. Both list only the current workbench's
--- connection; the query is previewed as SQL.
local config = require("database.config")
local history = require("database.core.history")
local storage = require("database.core.storage")

local M = {}

local function workbench()
	return require("database.ui.workbench")
end

---@class Database.PickerItem
---@field text string what is shown and matched
---@field query string the SQL
---@field preview {text: string, ft: string}

---@param title string
---@param items Database.PickerItem[]
---@param on_choice fun(item: Database.PickerItem)
---@param sql? boolean color each entry as SQL (treesitter)
local function pick(title, items, on_choice, sql)
	if #items == 0 then
		vim.notify("[database] " .. title .. ": nothing to pick", vim.log.levels.INFO)
		return
	end

	local ok, snacks = pcall(require, "snacks")
	if ok and snacks.picker then
		snacks.picker.pick({
			title = title,
			items = items,
			format = sql
					and function(item)
						local line = {}
						snacks.picker.highlight.format(item, item.text, line, { lang = "sql" })
						return line
					end
				or "text",
			preview = "preview",
			confirm = function(picker, item)
				picker:close()
				if item then
					on_choice(item)
				end
			end,
		})
		return
	end

	vim.ui.select(items, {
		prompt = title,
		format_item = function(item)
			return item.text
		end,
	}, function(item)
		if item then
			on_choice(item)
		end
	end)
end

--- The saved queries of this workbench's connection; the one picked opens in its tab (or
--- the tab it already has).
function M.saved_queries()
	local conn_name = workbench()._state().conn_name
	local items = {}
	for _, saved in ipairs(storage.list_queries(conn_name)) do
		local content = storage.load_query(conn_name, saved.name) or ""
		items[#items + 1] = {
			text = saved.name,
			name = saved.name,
			query = content,
			preview = { text = content, ft = "sql" },
		}
	end

	pick("Saved queries (" .. conn_name .. ")", items, function(item)
		workbench().open_saved_query(item.name, item.query, conn_name)
	end)
end

--- The history of this workbench's connection, newest first; the query picked opens in a new
--- tab, and runs too with `history.on_select = "execute"`.
function M.history()
	local conn_name = workbench()._state().conn_name
	local items = {}
	for _, entry in ipairs(history.get_all()) do
		if entry.conn_name == conn_name then
			local oneline = entry.query:gsub("%s+", " ")
			items[#items + 1] = {
				text = vim.trim(oneline),
				query = entry.query,
				preview = { text = entry.query, ft = "sql" },
			}
		end
	end

	pick("Query history (" .. conn_name .. ")", items, function(item)
		local wb = workbench()
		wb.open_editor_with_query(item.query)
		if config.get().history.on_select == "execute" then
			vim.cmd("stopinsert")
			vim.schedule(function()
				wb.execute_query()
			end)
		end
	end, true)
end

--- Map `keymaps.saved_query` / `keymaps.history_query` (global keymaps of the workbench) in
--- one of its buffers; every pane calls this for its own buffer.
---@param buf integer
function M.setup_keymaps(buf)
	if not buf or not vim.api.nvim_buf_is_valid(buf) then
		return
	end
	local keymaps = config.get().keymaps
	local maps = {
		{ keymaps.saved_query, M.saved_queries, "Pick a saved query" },
		{ keymaps.history_query, M.history, "Pick a query from the history" },
	}
	for _, map in ipairs(maps) do
		local lhs, fn, desc = map[1], map[2], map[3]
		if type(lhs) == "string" and lhs ~= "" then
			vim.keymap.set("n", lhs, fn, { buffer = buf, noremap = true, silent = true, desc = desc })
		end
	end
end

return M
