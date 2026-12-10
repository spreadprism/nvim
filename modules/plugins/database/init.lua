-- The database workbench (./lua: `require("database")`), with the old dbab setup, plus the
-- connections of the workspace file (`db.connection`, ./_workspace.lua).
--
-- The workbench reads its connection list (`require("database.config").options.connections`)
-- every time it needs it: the workspace connections are put into it when the plugin loads, and
-- again whenever the workspace file adds or removes one. Nothing here loads the plugin.

-- the workspace connections (`Database.Connection`), filled by ./_workspace.lua
local registry = { entries = {} }

--- Make the workbench's list the configured connections plus the workspace's (marked
--- `workspace`).
function registry.sync()
	local config = package.loaded["database.config"]
	if not (config and config.options) then
		return
	end
	local connections = vim.tbl_filter(function(conn)
		return not conn.workspace
	end, config.options.connections or {})
	for _, conn in ipairs(registry.entries) do
		connections[#connections + 1] = vim.tbl_extend("force", conn, { workspace = true })
	end
	config.options.connections = connections
end

package.loaded["workspace-db"] = registry

lze.load({
	"database",
	cmd = { "Database", "DatabaseClose", "DatabaseRestore" },
	after = function()
		require("database").setup({
			-- built by nix (./default.nix)
			engine = nixInfo(nil, "info", "database", "engine"),
			layout = {
				{ "editor", "sidebar" },
				{ "result", "history" },
			},
			history = {
				on_select = "load",
				query_display = "short",
			},
			sidebar = {
				use_brand_icon = true,
				use_brand_color = true,
			},
			result = {
				-- rows shown at a time (]p / [p: next / previous page)
				page_size = 100,
			},
			keymaps = {
				close = "<C-q>",
				saved_query = "<localleader>s",
				history_query = "<localleader>h",
				editor = {
					next_tab = "<S-Right>",
					prev_tab = "<S-Left>",
					close_tab = "<localleader>x",
					new_tab = "<localleader>n",
				},
				result = {},
			},
		})
		registry.sync()
	end,
})

wk.add({
	{ "<leader>b", group = "database" },
	{ "<leader>bb", "<cmd>Database<cr>", desc = "Open a database workbench" },
})
