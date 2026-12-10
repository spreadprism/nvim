local M = {}

---@param hex string|nil
---@param amount number (negative = darker, positive = lighter)
---@param blue_tint? number (add blue tint, default 0)
---@return string|nil
local function adjust_color(hex, amount, blue_tint)
	if not hex or hex == "" then
		return nil
	end
	blue_tint = blue_tint or 0
	-- Remove # if present
	hex = hex:gsub("^#", "")
	local r = tonumber(hex:sub(1, 2), 16)
	local g = tonumber(hex:sub(3, 4), 16)
	local b = tonumber(hex:sub(5, 6), 16)

	r = math.max(0, math.min(255, r + amount))
	g = math.max(0, math.min(255, g + amount))
	b = math.max(0, math.min(255, b + amount + blue_tint))

	return string.format("#%02x%02x%02x", r, g, b)
end

---@return string|nil
local function get_normal_bg()
	local normal = vim.api.nvim_get_hl(0, { name = "Normal" })
	if normal.bg then
		return string.format("#%06x", normal.bg)
	end
	return nil
end

function M.setup()
	-- Calculate zebra colors based on Normal background
	local normal_bg = get_normal_bg()

	-- Fallback colors if Normal bg is not available
	local row_odd_bg, row_even_bg
	if normal_bg then
		row_odd_bg = adjust_color(normal_bg, -10, 15) -- darker + blue tint
		row_even_bg = adjust_color(normal_bg, 5, 25) -- lighter + more blue tint
	else
		-- Fallback: use CursorLine bg or hardcoded dark colors
		local cursorline = vim.api.nvim_get_hl(0, { name = "CursorLine" })
		if cursorline.bg then
			row_odd_bg = string.format("#%06x", cursorline.bg)
			row_even_bg = adjust_color(row_odd_bg, 15)
		else
			-- Ultimate fallback for dark themes (blue tint)
			row_odd_bg = "#1e2230"
			row_even_bg = "#282c3f"
		end
	end

	-- Zebra highlights always update
	vim.api.nvim_set_hl(0, "DatabaseRowOdd", { bg = row_odd_bg })
	vim.api.nvim_set_hl(0, "DatabaseRowEven", { bg = row_even_bg })

	-- Header: blue bg, black text (get blue from Function highlight)
	local func_hl = vim.api.nvim_get_hl(0, { name = "Function" })
	local header_bg = func_hl.fg and string.format("#%06x", func_hl.fg) or "#61afef"
	vim.api.nvim_set_hl(0, "DatabaseHeader", { bg = header_bg, fg = "#000000", bold = true })

	-- Column separators take Comment's colour but none of its attributes.
	--
	-- Linking would inherit them, and most colourschemes make comments italic --
	-- which slants the one glyph in the grid whose whole job is to be a straight
	-- vertical line, and makes the columns look crooked.
	if vim.tbl_isempty(vim.api.nvim_get_hl(0, { name = "DatabaseSeparator" })) then
		local comment_hl = vim.api.nvim_get_hl(0, { name = "Comment", link = false })
		vim.api.nvim_set_hl(0, "DatabaseSeparator", {
			fg = comment_hl.fg and string.format("#%06x", comment_hl.fg) or nil,
			italic = false,
			bold = false,
			underline = false,
			undercurl = false,
			strikethrough = false,
			reverse = false,
		})
	end

	local highlights = {
		-- Window
		DatabaseFloat = { link = "NormalFloat" },
		DatabaseBorder = { link = "WinSeparator" },
		DatabaseTitle = { link = "Title" },

		-- Confirmation float
		DatabaseConfirmPrompt = { link = "Question" },

		-- Grid
		-- Separator is set below, not linked: see the comment there.
		DatabaseCellActive = { link = "CursorLine" },

		-- Data Types
		DatabaseNull = { link = "Comment" },
		DatabaseNumber = { link = "Number" },
		DatabaseString = { link = "Normal" },
		DatabaseBoolean = { link = "Boolean" },
		DatabaseDateTime = { link = "Special" },
		DatabaseUuid = { link = "Constant" },
		DatabaseJson = { link = "Function" },
		DatabaseBinary = { link = "Constant" },
		-- a value too long to be sent whole: shown shortened, never editable
		DatabaseCut = { link = "WarningMsg" },
		-- transaction badges of the result winbar
		DatabaseTx = { link = "DiffChange" },
		DatabaseTxFailed = { link = "DiffDelete" },

		-- Schema
		DatabaseTable = { link = "Type" },
		DatabaseKey = { link = "Keyword" },
		DatabasePK = { link = "DiagnosticError", bold = true },
		DatabaseFK = { link = "Function", bold = true },

		-- Sidebar (DB type icons)
		DatabaseIconDb = { link = "Number" },
		DatabaseIconPostgres = { fg = "#4169E1", bold = true },
		DatabaseIconMysql = { fg = "#4479A1", bold = true },
		DatabaseIconSqlite = { fg = "#003B57", bold = true },
		DatabaseIconMariadb = { fg = "#003545", bold = true },
		DatabaseIconRedis = { fg = "#FF4438", bold = true },
		DatabaseIconMongodb = { fg = "#47A248", bold = true },

		-- Sidebar (icon colors)
		DatabaseSidebarIconConnection = { link = "Number" },
		DatabaseSidebarIconActive = { link = "String" },
		DatabaseSidebarIconNewQuery = { link = "Function" },
		DatabaseSidebarIconBuffers = { link = "Function" },
		DatabaseSidebarIconSaved = { link = "Keyword" },
		DatabaseSidebarIconSchemas = { link = "Special" },
		DatabaseSidebarIconSchema = { link = "Type" },
		DatabaseSidebarIconTable = { link = "Type" },
		DatabaseSidebarIconColumn = { link = "Function" },
		DatabaseSidebarIconPK = { link = "ErrorMsg" },
		-- Sidebar (text)
		DatabaseSidebarText = { link = "Normal" },
		DatabaseSidebarTextActive = { link = "String", bold = true },
		DatabaseSidebarType = { link = "Comment" },

		-- History
		DatabaseHistoryHeader = { link = "Title", bold = true },
		DatabaseHistoryRowOdd = { bg = row_odd_bg },
		DatabaseHistoryRowEven = { bg = row_even_bg },
		DatabaseHistoryTime = { link = "Comment" },
		DatabaseHistoryVerb = { link = "Keyword" },
		DatabaseHistoryTarget = { link = "Type" },
		DatabaseHistoryDuration = { link = "Number" },
		DatabaseHistoryConnName = { link = "Normal" },
		DatabaseHistorySelect = { link = "Function" },
		DatabaseHistoryInsert = { link = "String" },
		DatabaseHistoryUpdate = { link = "Type" },
		DatabaseHistoryDelete = { link = "ErrorMsg" },
		DatabaseHistoryCreate = { link = "String" },
		DatabaseHistoryDrop = { link = "ErrorMsg" },
		DatabaseHistoryAlter = { link = "Special" },
		DatabaseHistoryTruncate = { link = "WarningMsg" },
		-- History hints
		DatabaseHistoryHintWhere = { link = "WarningMsg" },
		DatabaseHistoryHintJoin = { link = "Special" },
		DatabaseHistoryHintOrder = { link = "Keyword" },
		DatabaseHistoryHintGroup = { link = "Type" },
		DatabaseHistoryHintLimit = { link = "Number" },

		-- Tab bar
		DatabaseTabActive = { bg = "#3a3a4a", bold = true },
		DatabaseTabActiveIcon = { bg = "#3a3a4a", fg = "#a6e3a1" },
		DatabaseTabInactive = { link = "Comment" },
		DatabaseTabInactiveIcon = { link = "Comment" },
		DatabaseTabModified = { link = "WarningMsg" },
		DatabaseTabIconSaved = { link = "String" },
		DatabaseTabIconUnsaved = { link = "Function" },
		DatabaseTabbarBg = { link = "Normal" },
	}

	for name, opts in pairs(highlights) do
		local existing = vim.api.nvim_get_hl(0, { name = name })
		if vim.tbl_isempty(existing) then
			vim.api.nvim_set_hl(0, name, opts)
		end
	end

	local cfg = require("database.config").get()
	if cfg.highlights then
		for name, opts in pairs(cfg.highlights) do
			vim.api.nvim_set_hl(0, name, opts)
		end
	end
end

return M
