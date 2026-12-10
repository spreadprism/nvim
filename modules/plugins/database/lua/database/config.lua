--- See lua/database/types.lua for type definitions

local M = {}

--- Layout presets
---@type table<string, { layout: Database.Layout, sidebar_width: number, history_width: number }>
M.layout_presets = {
	classic = {
		layout = {
			{ "sidebar", "editor" },
			{ "history", "result" },
		},
		sidebar_width = 0.2,
		history_width = 0.2,
	},
	wide = {
		layout = {
			{ "sidebar", "editor", "history" },
			{ "result" },
		},
		sidebar_width = 0.33,
		history_width = 0.33,
	},
}

---@type Database.Config
M.defaults = {
	connections = {},
	-- The engine binary (`database-engine`). nil: looked up on PATH.
	engine = nil,
	-- How long the UI waits for an answer it cannot draw without (ms).
	query_timeout = 15000,
	layout = "classic",
	sidebar = {
		width = 0.2,
		use_brand_icon = false,
		use_brand_color = false,
		show_brand_name = false,
		show_system_schemas = true,
	},
	editor = {
		show_tabbar = true,
		upper_keywords = true,
	},
	result = {
		-- display cells of one column's content in the grid; a longer value is replaced by its
		-- column's placeholder, or cut with "…" (a header is cut); the cell float shows it
		-- whole. 0 / false: no limit
		max_width = 120,
		max_height = 20,
		show_line_number = true,
		header_align = "fit",
		style = "table",
		sticky_header = true,
		focus_on_execute = false,
		-- Rows shown at a time; the rest are a page away.
		page_size = 100,
		-- Rows the engine keeps of one result; beyond that the result is cut.
		max_rows = 10000,
		-- Bytes of one value sent to the editor; a longer one is cut and read-only.
		max_cell = 16384,
		-- what a value longer than max_width becomes instead of being cut (NULL stays NULL);
		-- the cell float (`keymaps.result.open_cell` / `view_floating`) shows it whole
		placeholders = {
			-- by column name: a list (shown as "•••") or a map name -> text
			name = {},
			-- by kind (`json`, `binary`, ...: the engine's class) or type name (`jsonb`)
			ft = {},
		},
	},
	history = {
		width = 0.2,
		style = "compact",
		max_entries = 100,
		on_select = "execute",
		persist = true,
		filter_by_connection = true,
		format = nil,
		query_display = "auto",
		short_hints = { "where", "join", "order", "group", "limit" },
	},
	keymaps = {
		open = "<Leader>db",
		execute = "<CR>",
		close = "q",
		-- pickers (snacks), from any pane of the workbench
		saved_query = "<Leader>s",
		history_query = "<Leader>h",

		sidebar = {
			-- `<CR>` on a table or view: pick select n rows / describe (a new query tab);
			-- on anything else: what toggle_expand does
			table_actions = "<CR>",
			toggle_expand = { "o", "<Tab>" },
			refresh = "R",
			rename = "r",
			new_query = "n",
			copy_name = "y",
			insert_template = "i",
			delete = "d",
			copy_query = "c",
			paste_query = "p",
			-- `<Tab>` toggles a node here; false: no key
			to_editor = false,
			to_history = "<S-Tab>",
		},

		history = {
			select = "<CR>",
			execute = "R",
			copy = "y",
			delete = "d",
			clear = "C",
			to_sidebar = "<Tab>",
			to_result = "<S-Tab>",
		},

		editor = {
			execute_visual = "<CR>",
			execute_insert = "<C-CR>",
			execute_leader = "<Leader>r",
			save = "<C-s>",
			next_tab = "gt",
			prev_tab = "gT",
			close_tab = "<Leader>w",
			new_tab = "<Leader>n",
			to_result = "<Tab>",
			to_sidebar = "<S-Tab>",
			cancel = "<C-c>",
		},

		result = {
			-- the cell under the cursor in a float: its whole value, edited there
			-- when the grid is editable; the same key closes it
			open_cell = { "<CR>", "<Tab>" },
			-- the cell in a float, formatted (JSON pretty-printed, minified back), like an LSP
			-- hover: shown, then entered on a second press; moving in the grid closes it
			view_floating = "K",
			-- one cell at a time (a count repeats); false: no key
			right_cell = false,
			left_cell = false,
			up_cell = false,
			down_cell = false,
			-- `y` / `Y` stay Vim's yank (the hidden row ids are left out of it)
			yank_row = "gy",
			-- one more key for yank_row (to the "+ register too); false: none
			copy_json = false,
			-- drop the unsaved edits of the page (the rows as read again); false: no key
			clear_modifications = false,
			yank_all = "gY",
			next_page = "]p",
			prev_page = "[p",
			next_result = "]r",
			prev_result = "[r",
			cancel = "<C-c>",
			-- `<Tab>` opens a cell here; false: no key
			to_sidebar = false,
			to_editor = "<S-Tab>",
		},
	},
	highlights = {},
	hooks = {},
	debug = {
		history = 500,
		runs = 50,
	},
}

---@type Database.Config|nil
M.options = nil

M._has_legacy_config = false

--- Migrate legacy ui.* config to flat structure
---@param opts table
---@return table
local function migrate_legacy(opts)
	if not opts.ui then
		return opts
	end

	vim.notify("[database] 'ui.*' config is deprecated. Use flat config instead.", vim.log.levels.WARN)
	M._has_legacy_config = true
	local ui = opts.ui
	opts.ui = nil

	if ui.layout and not opts.layout then
		opts.layout = ui.layout
	end
	if ui.sidebar then
		opts.sidebar = vim.tbl_deep_extend("force", opts.sidebar or {}, ui.sidebar)
	end
	if ui.editor then
		opts.editor = vim.tbl_deep_extend("force", opts.editor or {}, ui.editor)
	end
	if ui.grid then
		opts.result = vim.tbl_deep_extend("force", opts.result or {}, ui.grid)
	end
	if ui.result then
		opts.result = vim.tbl_deep_extend("force", opts.result or {}, ui.result)
	end
	if ui.history then
		opts.history = vim.tbl_deep_extend("force", opts.history or {}, ui.history)
	end

	return opts
end

---@param opts? Database.Config
function M.setup(opts)
	local user_opts = opts or {}
	user_opts = migrate_legacy(user_opts)
	if user_opts.grid then
		vim.notify("[database] 'grid' is deprecated, use 'result' instead.", vim.log.levels.WARN)
		if not user_opts.result then
			user_opts.result = user_opts.grid
		end
		user_opts.grid = nil
	end
	if user_opts.schema then
		vim.notify("[database] 'schema' is deprecated, use 'sidebar' instead.", vim.log.levels.WARN)
		user_opts.sidebar = vim.tbl_deep_extend("force", user_opts.sidebar or {}, user_opts.schema)
		user_opts.schema = nil
	end
	M.options = vim.tbl_deep_extend("force", {}, M.defaults, user_opts)
	M._apply_layout_preset()
end

--- Apply layout preset if layout is a string
function M._apply_layout_preset()
	if not M.options then
		return
	end

	local layout = M.options.layout
	if type(layout) == "string" then
		local preset = M.layout_presets[layout]
		if preset then
			M.options.layout = preset.layout
			if M.options.sidebar.width == M.defaults.sidebar.width then
				M.options.sidebar.width = preset.sidebar_width
			end
			if M.options.history.width == M.defaults.history.width then
				M.options.history.width = preset.history_width
			end
		else
			vim.notify("[database] Unknown layout preset: " .. layout .. ". Using 'classic'.", vim.log.levels.WARN)
			M.options.layout = M.layout_presets.classic.layout
		end
	end
end

---@return Database.Config
function M.get()
	if not M.options then
		M.options = vim.tbl_deep_extend("force", {}, M.defaults)
		M._apply_layout_preset()
	end
	return M.options
end

return M
