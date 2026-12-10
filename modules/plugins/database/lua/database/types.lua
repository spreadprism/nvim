---@meta
--- Database Type Definitions
--- This file contains all type definitions for the database.nvim plugin.

---============================================================================
--- Configuration Types
---============================================================================

---@alias Database.ExecutorBackend "cli"|"dadbod"

---@class Database.Config
---@field connections Database.Connection[]
---@field executor Database.ExecutorBackend Executor backend ("cli" = self-contained, "dadbod" = vim-dadbod)
---@field layout Database.Layout Declarative layout configuration
---@field sidebar Database.SidebarConfig
---@field editor Database.EditorConfig
---@field result Database.ResultConfig
---@field history Database.HistoryConfig
---@field keymaps Database.Keymaps
---@field highlights? table<string, table> Highlight group overrides (nvim_set_hl opts)
---@field hooks? Database.HooksConfig Connection lifecycle hooks (all connections)
---@field debug Database.DebugConfig What `:Database debug` keeps and shows

---@class Database.DebugConfig
---@field history integer Max recorded events kept in memory (0 disables recording)
---@field runs integer Max executions shown in the dump (0 = all)

---@alias Database.HookEvent "pre_open"|"post_open"|"pre_close"|"post_close"
---@alias Database.Hook fun(ctx: Database.HookContext, done?: fun(ok: boolean, err?: string))

---@class Database.HookContext
---@field conn_name string Connection the workbench is pinned to
---@field url string|nil Resolved connection URL
---@field db_type string|nil
---@field event Database.HookEvent
---@field workbench table|nil Present for post_open and the close events

---@class Database.HooksConfig
---@field pre_open? Database.Hook|Database.Hook[] Before the connection is opened; may refuse
---@field post_open? Database.Hook|Database.Hook[] After the workbench is built
---@field pre_close? Database.Hook|Database.Hook[] Before the workbench is torn down
---@field post_close? Database.Hook|Database.Hook[] After the workbench is torn down

---@class Database.Connection
---@field name string Connection display name
---@field url string Database connection URL (supports env vars like $DATABASE_URL)
---@field hooks? Database.HooksConfig Lifecycle hooks for this connection only

---@alias Database.ResultStyle "table"|"json"|"raw"|"vertical"|"markdown"

---@class Database.SidebarConfig
---@field width number Width as percentage (0.1~1.0)
---@field use_brand_icon boolean Use per-DB brand icons (default false, uses generic db icon)
---@field use_brand_color boolean Use per-DB brand colors for icons (default false)
---@field show_brand_name boolean Show DB type label like [postgres] (default false)
---@field show_system_schemas boolean Show system schemas (pg_catalog, information_schema)

---@class Database.EditorConfig
---@field show_tabbar boolean Show the tab bar above the editor
---@field upper_keywords? boolean Uppercase SQL keywords on leaving insert mode

---@alias Database.HeaderAlign "fit"|"full"

---@class Database.ResultPlaceholders
---@field name? string[]|table<string, string> Column names (replaced by "•••"), or name -> text
---@field ft? table<string, string> Kind (`json`, `binary`, ...) or type name (`jsonb`) -> text
--- (only a value longer than `max_width` is replaced)

---@class Database.ResultConfig
---@field max_width number|false Display cells of a column's content (and header); longer is replaced or cut with "…"
---@field placeholders? Database.ResultPlaceholders What a value longer than max_width becomes, per column
---@field page_size? number Rows shown at a time
---@field max_rows? number Rows the engine keeps of one result
---@field max_cell? number Bytes of one value sent to the editor
---@field max_height number Maximum grid height
---@field show_line_number boolean Show line numbers in result grid
---@field header_align Database.HeaderAlign Winbar metadata alignment ("fit" = align to grid, "full" = align to window edge)
---@field style? Database.ResultStyle Result display style
---@field sticky_header? boolean Pin the column header to the top of the result pane while scrolling
---@field focus_on_execute? boolean Move the cursor to the result pane after running a query

---@alias Database.HistoryField "icon"|"time"|"dbname"|"query"|"duration"

---@alias Database.ShortHint "where"|"join"|"order"|"group"|"limit"

---@class Database.HistoryConfig
---@field width number Width as percentage (0.1~1.0)
---@field style? "compact"|"detailed" History display style (default "compact")
---@field max_entries number Maximum history entries (default 100)
---@field on_select "execute"|"load" Action when selecting history item
---@field persist boolean Whether to persist history to disk
---@field filter_by_connection boolean Filter history by current connection (default true)
---@field format? Database.HistoryField[] Fields to show and their order (nil = auto based on filter_by_connection)
---@field query_display "short"|"full"|"auto" How to display query
---@field short_hints? Database.ShortHint[] Hints to show in short mode

---@class Database.Keymaps
---@field open string Keymap to open database
---@field execute string Keymap to execute query (Global)
---@field close string Keymap to close database (Global)
---@field saved_query string|false Pick a saved query of the connection (snacks picker) and open it (Global)
---@field history_query string|false Pick a query of the connection's history (snacks picker) and open it (Global)
---@field sidebar Database.SidebarKeymaps
---@field history Database.HistoryKeymaps
---@field editor Database.EditorKeymaps
---@field result Database.ResultKeymaps

---@class Database.SidebarKeymaps
---@field toggle_expand string|string[] Toggle expand/collapse or open query
---@field table_actions string|string[]|false On a table / view: select n rows or describe it, in a new query tab
---@field refresh string Refresh sidebar
---@field rename string Rename saved query
---@field new_query string Create new query
---@field copy_name string Copy node name
---@field insert_template string Insert table query template
---@field delete string Delete saved query
---@field copy_query string Copy saved query content
---@field paste_query string Paste saved query
---@field to_editor string|false Move focus to editor
---@field to_history string Move focus to history

---@class Database.HistoryKeymaps
---@field select string Select entry (load or execute)
---@field execute string Re-execute query
---@field copy string Copy query text
---@field delete string Delete entry
---@field clear string Clear all history
---@field to_sidebar string Move focus to sidebar
---@field to_result string Move focus to result

---@class Database.EditorKeymaps
---@field execute_visual string Execute only the visual selection (visual mode)
---@field execute_insert string Execute query in insert mode
---@field execute_leader string Execute query with leader
---@field save string Save current query
---@field next_tab string Next query tab
---@field prev_tab string Previous query tab
---@field close_tab string Close current tab
---@field new_tab string Open a new empty query tab
---@field to_result string Move focus to result
---@field to_sidebar string Move focus to sidebar

---@class Database.ResultKeymaps
---@field open_cell string|string[] Open the cell under the cursor in a float (again: close it)
---@field view_floating string|string[]|false The cell in a float, formatted (edited like `open_cell`); like a hover (again: enter it)
---@field yank_row string Yank current row as JSON
---@field copy_json string|string[]|false Another key for yank_row
---@field clear_modifications string|string[]|false Drop the unsaved edits of the page
---@field right_cell string|string[]|false Next cell
---@field left_cell string|string[]|false Previous cell
---@field up_cell string|string[]|false Cell above
---@field down_cell string|string[]|false Cell below
---@field yank_all string Yank all rows as JSON
---@field next_page string
---@field prev_page string
---@field next_result string
---@field prev_result string
---@field cancel string
---@field to_sidebar string|false Move focus to sidebar
---@field to_editor string Move focus to editor

-- Aliases for backward compatibility
---@alias DatabaseConfig Database.Config
---@alias DatabaseConnection Database.Connection
---@alias DatabaseGridConfig Database.ResultConfig
---@alias DatabaseHistoryConfig Database.HistoryConfig
---@alias DatabaseHistoryEntry Database.HistoryEntry
---@alias DatabaseKeymaps Database.Keymaps

---============================================================================
--- Database Schema Types
---============================================================================

---@class Database.Schema
---@field name string Schema name
---@field table_count number Number of tables in schema

---@class Database.Table
---@field name string Table name
---@field type "table"|"view" Table type

---@class Database.Column
---@field name string Column name
---@field data_type string SQL data type
---@field is_nullable boolean Whether column allows NULL
---@field is_primary boolean Whether column is primary key

-- Aliases for backward compatibility
---@alias DatabaseSchema Database.Schema
---@alias DatabaseTable Database.Table
---@alias DatabaseColumn Database.Column

---============================================================================
--- History Types
---============================================================================

---@class Database.HistoryEntry
---@field query string SQL query text
---@field timestamp number Unix timestamp
---@field conn_name string Connection name
---@field duration_ms? number Execution time in milliseconds
---@field row_count? number Number of rows returned

---============================================================================
--- Query Types
---============================================================================

---@class Database.QueryResult
---@field columns string[] Column names
---@field rows string[][] Row data (each row is array of cell values)
---@field row_count number Total number of rows
---@field raw string Raw query output
---@field types? string[] Column types
---@field classes? string[] Column kinds (number, string, json, ...)
---@field cut? table<integer, table<integer, boolean>> Cells the engine cut
---@field views? Database.CellView[] How each column is shown in the grid (`parser.mask`)
---@field shown? table<integer, string[]> Text of each cell in the grid, row 0 the header
---@field masked? table<integer, table<integer, "placeholder"|"short">> Cells not shown whole

---@class Database.QueryTab
---@field buf number Buffer number
---@field name string Tab display name
---@field conn_name string Associated connection name
---@field modified boolean Whether buffer has unsaved changes
---@field is_saved boolean Whether query is saved to disk

-- Aliases for backward compatibility
---@alias DatabaseQueryResult Database.QueryResult
---@alias QueryTab Database.QueryTab

---============================================================================
--- UI Types
---============================================================================

---@alias Database.SidebarNodeType
---| "header"
---| "connection"
---| "queries"
---| "buffers"
---| "saved_queries"
---| "new_query_action"
---| "saved_query"
---| "open_buffer"
---| "schemas"
---| "schema"
---| "tables"
---| "table"
---| "view"
---| "column"

---@class Database.SidebarNode
---@field type Database.SidebarNodeType Node type
---@field name string Display name
---@field expanded boolean Whether node is expanded
---@field depth number Indentation depth
---@field data_type? string Column data type (for column nodes)
---@field is_primary? boolean Is primary key (for column nodes)
---@field parent? string Parent connection name
---@field schema? string Schema name (for table nodes)
---@field action? string Action to perform on select
---@field query_path? string Path to saved query file
---@field tab_index? number Index in query_tabs array

-- Aliases for backward compatibility
---@alias SidebarNode Database.SidebarNode
---@alias SidebarNodeType Database.SidebarNodeType

---@alias Database.DatabaseType "postgres"|"mysql"|"sqlite"|"unknown"

---============================================================================
--- Layout Types
---============================================================================

---@alias Database.LayoutComponent "sidebar"|"editor"|"history"|"result"

---@alias Database.LayoutRow Database.LayoutComponent[]

---@alias Database.LayoutPreset "classic"|"wide"

---@alias Database.Layout Database.LayoutRow[]|Database.LayoutPreset

---============================================================================
--- Highlight Groups (documentation only)
---============================================================================

--- Result Grid:
---   DatabaseHeader, DatabaseRowOdd, DatabaseRowEven, DatabaseSeparator
--- Data Types:
---   DatabaseNull, DatabaseNumber, DatabaseString, DatabaseBoolean, DatabaseDateTime, DatabaseUuid, DatabaseJson
--- Schema:
---   DatabaseTable, DatabaseKey, DatabasePK, DatabaseFK
--- Tab Bar:
---   DatabaseTabActive, DatabaseTabInactive, DatabaseTabActiveIndicator, DatabaseTabIconSaved, DatabaseTabIconUnsaved
--- Sidebar:
---   DatabaseSidebarIcon*, DatabaseSidebarText, DatabaseSidebarTextActive, DatabaseSidebarType
--- History:
---   DatabaseHistoryHeader, DatabaseHistoryTime, DatabaseHistoryVerb, DatabaseHistoryTarget, DatabaseHistoryDuration
