---@module 'fyler'

-- type of the entry under the cursor ("directory", "file", "link", ...), nil on a line
-- that isn't an entry
---@param instance fyler.Finder
---@return string?
local function cursor_type(instance)
	local entry = require("fyler.finder").parse_cursor_line(instance)
	return entry and entry.type
end

---@type fyler.Mapping
local enter = {
	action = function(instance)
		if cursor_type(instance) == "directory" then
			instance:visit({ cursor = true })
		else
			instance:select({ close = true })
		end
	end,
	opts = { desc = "Enter directory / open file" },
}

-- fyler's `nvim_web_devicons` provider, with a second space after the icon (fyler adds one)
---@param fs_type string
---@param fs_path string
---@param state { expanded: boolean }?
---@return string icon, string? hl
local function icon(fs_type, fs_path, state)
	if fs_type == "directory" then
		-- nf-md-folder_open / nf-md-folder
		return (state and state.expanded and "\u{f0770}" or "\u{f024b}") .. " ", "FylerDirectoryIcon"
	end
	local glyph, hl = require("nvim-web-devicons").get_icon(vim.fs.basename(fs_path))
	return (glyph or "") .. " ", hl
end

-- neovim was started on a directory (`nvim .`): fyler has to draw it right away
local dir_arg = false
for _, arg in ipairs(vim.fn.argv()) do
	if vim.fn.isdirectory(arg) == 1 then
		dir_arg = true
		break
	end
end

-- Lazy unless started on a directory. Loaded by `:Fyler` (the `-` / `_` keymaps below),
-- a `require("fyler")`, or the first directory buffer (the autocmd below).
lze.load({
	"fyler",
	lazy = not dir_arg,
	cmd = "Fyler",
	after = function()
		pcall(vim.api.nvim_del_augroup_by_name, "fyler_lazy_dir")
		-- lets the other files of this dir register extensions before setup (./git_ignored.lua)
		vim.api.nvim_exec_autocmds("User", { pattern = "FylerSetupPre", modeline = false })
		-- `use_as_default_explorer` (default true) replaces netrw: directory buffers
		-- (`nvim <dir>`, `:e <dir>`) open in fyler
		require("fyler").setup({
			-- no icon provider by default; `icon` reads the `icons = "devicon"` module
			integrations = { icon = icon },
			auto_confirm_simple_mutation = true,
			-- fyler turns line numbers off for its window, these are applied after its defaults
			win_opts = {
				number = true,
			},
			-- keyed by extension name (a list of names is not accepted)
			extensions = {
				git = { enabled = true },
				-- ours, registered by ./git_ignored.lua
				git_ignored = { enabled = true },
				-- ours, registered by ./symlink.lua
				symlink = { enabled = true },
				watcher = { enabled = true },
			},
			ui = {
				indent_guides = true,
				hidden_items = {
					switches = {},
				},
			},
			-- keymaps inside the fyler buffer; the defaults not listed here are kept
			mappings = {
				n = {
					["<CR>"] = enter,
					["<Tab>"] = {
						action = function(instance)
							-- `select` toggles a directory, but would open a file
							if cursor_type(instance) == "directory" then
								instance:select()
							end
						end,
						opts = { desc = "Open / close directory" },
					},
					["<S-Tab>"] = {
						action = function(instance)
							-- `state.meta` holds the expanded state per directory; the root stays open
							local state = instance.state
							for key in pairs(state.meta) do
								state.meta[key] = false
							end
							state:toggle(state.pseudo_root_path, true)
							instance:refresh({ recursive = true })
						end,
						opts = { desc = "Close all directories" },
					},
					["-"] = {
						-- like oil: up one directory, the cursor on the one we came from
						action = function(instance)
							local from = instance.state.pseudo_root_path
							instance:visit({ parent = true })
							-- visit's refresh is still running: this one is queued after it, and its
							-- `_view.lnum` is where fyler puts the cursor once the tree is drawn
							instance:refresh({
								callback = function()
									local key = require("fyler.lib.path").to_key(from)
									local id = require("fyler.state").store_path_id[key]
									---@diagnostic disable-next-line: invisible
									local line = id and instance._id_to_line and instance._id_to_line[id]
									if line then
										---@diagnostic disable-next-line: invisible
										instance._view.lnum = line
									end
								end,
							})
						end,
						opts = { desc = "Go to parent directory" },
					},
					-- like oil's `actions.close`: back to the buffer fyler was opened from (an empty
					-- one if there is none) instead of the global <C-q> (`:q`) closing the window
					["<C-q>"] = {
						action = "close",
						opts = { desc = "Close finder" },
					},
					-- like oil's `actions.cd`: the directory shown becomes the (global) cwd.
					-- Replaces fyler's default `.` (enter the directory under the cursor, <CR> here).
					["."] = {
						action = function(instance)
							local root = instance.state.pseudo_root_path
							vim.cmd.cd({ args = { vim.fn.fnameescape(root) }, mods = { silent = true } })
							-- no `DirChanged` here: fyler already `:tcd`'d to `root`, so the effective cwd
							-- does not change. Switch the workspace / direnv env ourselves (no-ops when the
							-- file is the same).
							if _G.workspace then
								workspace.reload()
							end
							if _G.direnv then
								direnv.reload()
							end
							vim.notify("cwd: " .. vim.fn.fnamemodify(root, ":~"))
							-- the winbar's breadcrumb starts at the cwd
							vim.cmd.redrawstatus({ bang = true })
						end,
						opts = { desc = "Set cwd to this directory" },
					},
					["_"] = {
						action = function(instance)
							-- global cwd: fyler `:tcd`s to its root, so the tab's cwd follows the tree
							instance:visit({ path = vim.fs.normalize(vim.fn.getcwd(-1, -1)) })
						end,
						opts = { desc = "Go to current working directory" },
					},
				},
			},
			-- the kind presets win over `mappings` and both bind <CR> by default
			kind_presets = {
				replace = { mappings = { n = { ["<CR>"] = enter } } },
				floating = { mappings = { n = { ["<CR>"] = enter } } },
			},
		})
	end,
})

-- Until fyler is loaded, nothing of it watches directory buffers: load it on the first one
-- (`:e <dir>`), then hand the buffer to fyler's own BufEnter hook.
if not dir_arg then
	local group = vim.api.nvim_create_augroup("fyler_lazy_dir", { clear = true })
	-- netrw would open the directory first: drop its hook, like fyler's setup does
	vim.api.nvim_create_autocmd("VimEnter", {
		group = group,
		once = true,
		command = "silent! autocmd! FileExplorer *",
	})
	vim.api.nvim_create_autocmd("BufEnter", {
		group = group,
		callback = function(ev)
			if vim.fn.isdirectory(vim.api.nvim_buf_get_name(ev.buf)) == 0 then
				return
			end
			lze.trigger_load("fyler") -- `after` deletes this group
			vim.api.nvim_exec_autocmds("BufEnter", { group = "FylerFinder", buffer = ev.buf, modeline = false })
		end,
	})
end

---@param dir string
local function open(dir)
	vim.cmd(("Fyler root_path=%s"):format(vim.fn.fnameescape(dir)))
end

-- from any other buffer
wk.add({
	{
		"-",
		function()
			local name = vim.api.nvim_buf_get_name(0)
			-- unnamed or non-file buffers (terminal, ...) fall back to the cwd
			open((name == "" or vim.bo.buftype ~= "") and vim.fn.getcwd(-1, -1) or vim.fn.fnamemodify(name, ":p:h"))
		end,
		mode = "n",
		desc = "Open filesystem",
	},
	{
		"_",
		function()
			open(vim.fn.getcwd(-1, -1))
		end,
		mode = "n",
		desc = "Open current working directory",
	},
})
