-- Diffview (diffview-plus), the old config's setup. Default keymaps off; per context:
--   view          <Down>/<Up> file, <Right>/<Left> hunk, <localleader>s / u stage / unstage the
--                 file, gf open it, - toggle the file panel, <C-q> close
--   file panel    <CR> open, j/k, s / u stage / unstage, S / U all, R refresh
--   merge tool    ]x / [x conflict, <localleader>c{o,t,b,a,x} choose (capital: whole file),
--                 <localleader>cs{o,t,b} take a whole side, <localleader>d{o,t,b} take the hunk
--   history       <CR> open, j/k, y copy the hash
--   everywhere    <localleader>? help
-- Global: <leader>gs working tree, <leader>gd diff against a branch, <leader>gh file history
-- (visual: of the selected lines).

local cmds = {
	"DiffviewOpen",
	"DiffviewToggle",
	"DiffviewClose",
	"DiffviewFileHistory",
	"DiffviewDiffFiles",
	"DiffviewFocusFiles",
	"DiffviewToggleFiles",
	"DiffviewRefresh",
}

lze.load({
	"diffview",
	cmd = cmds,
	after = function()
		local actions = require("diffview.actions")

		---@param mode string|string[]
		---@param lhs string
		---@param rhs string|function
		---@param desc string
		local function map(mode, lhs, rhs, desc)
			return { mode, lhs, rhs, { desc = desc } }
		end
		local nx = { "n", "x" }

		--- diffview only exposes a *toggle*, so make stage / unstage directional by running the
		--- toggle only when the entry is on the expected side
		---@param stage boolean true to stage, false to unstage
		local function stage_entry(stage)
			return function()
				local view = require("diffview.lib").get_current_view() --[[@as DiffView?]]
				if not view or not view.infer_cur_file then
					return
				end

				-- a multi-file selection toggles per entry, which is already directional for each
				local selected = view.panel.get_selected_files and view.panel:get_selected_files() or {}
				if #selected > 0 then
					return actions.toggle_stage_entry()
				end

				local entry = view:infer_cur_file(true)
				if not entry then
					return
				end

				if (entry.kind == "staged") ~= stage then
					actions.toggle_stage_entry()
				end
			end
		end

		--- `]c` / `[c` only work in real diff windows; the `diff1_inline` layout renders with
		--- `diff=false` and needs diffview's own hunk walker
		---@param next boolean
		local function jump_hunk(next)
			return function()
				if vim.wo.diff then
					vim.cmd("normal! " .. (next and "]c" or "[c"))
					return
				end
				local jump = next and actions.next_inline_hunk or actions.prev_inline_hunk
				jump()
			end
		end

		--- `actions.toggle_files` opens the panel *and* focuses it; keep the cursor in the diff
		local function toggle_files()
			local view = require("diffview.lib").get_current_view() --[[@as DiffView?]]
			if view and view.panel then
				view.panel:toggle(false)
			end
		end

		-- every context
		local shared = {
			map("n", "<C-q>", "<cmd>DiffviewClose<cr>", "Quit"),
		}

		--- `<C-q>` closes the whole view, except in the auxiliary panels where it only dismisses
		--- the panel itself
		local function panel(context)
			return {
				map("n", "<C-q>", actions.close, "Close panel"),
				map("n", "<localleader>?", actions.help(context), "Help"),
			}
		end

		--- pull the hunk under the cursor (or in the visual range) from a side
		---@param context string|string[] keymap groups listed by the help panel
		---@param base? boolean the BASE window only exists in 4-way layouts
		local function hunk_choosing(context, base)
			local maps = {
				map(nx, "<localleader>do", actions.diffget("ours"), "Take hunk from OURS"),
				map(nx, "<localleader>dt", actions.diffget("theirs"), "Take hunk from THEIRS"),
				map("n", "<localleader>?", actions.help(context), "Help"),
			}
			if base then
				table.insert(maps, map(nx, "<localleader>db", actions.diffget("base"), "Take hunk from BASE"))
			end
			return maps
		end

		-- conflict resolution, only meaningful in the merge tool's layouts
		local conflict = {
			map("n", "]x", actions.next_conflict, "Next conflict"),
			map("n", "[x", actions.prev_conflict, "Previous conflict"),
			-- the conflict under the cursor
			map("n", "<localleader>co", actions.conflict_choose("ours"), "Choose OURS"),
			map("n", "<localleader>ct", actions.conflict_choose("theirs"), "Choose THEIRS"),
			map("n", "<localleader>cb", actions.conflict_choose("base"), "Choose BASE"),
			map("n", "<localleader>ca", actions.conflict_choose("all"), "Choose all versions"),
			map("n", "<localleader>cx", actions.conflict_choose("none"), "Delete conflict region"),
			-- every conflict in the file
			map("n", "<localleader>cO", actions.conflict_choose_all("ours"), "Choose OURS for the file"),
			map("n", "<localleader>cT", actions.conflict_choose_all("theirs"), "Choose THEIRS for the file"),
			map("n", "<localleader>cB", actions.conflict_choose_all("base"), "Choose BASE for the file"),
			map("n", "<localleader>cA", actions.conflict_choose_all("all"), "Choose all versions for the file"),
			map("n", "<localleader>cX", actions.conflict_choose_all("none"), "Delete all conflict regions"),
			-- replace the whole MERGED buffer with one side, markers and all
			map("n", "<localleader>cso", actions.conflict_choose_side("ours"), "Take the whole OURS side"),
			map("n", "<localleader>cst", actions.conflict_choose_side("theirs"), "Take the whole THEIRS side"),
			map("n", "<localleader>csb", actions.conflict_choose_side("base"), "Take the whole BASE side"),
		}

		-- context -> extra maps, merged on top of `shared`
		local per_context = {
			-- single window: nothing to `:diffget` from, markers only
			diff1 = vim.list_extend(vim.list_slice(conflict), {
				map("n", "<localleader>?", actions.help({ "view", "diff1" }), "Help"),
			}),
			diff3 = vim.list_extend(vim.list_slice(conflict), hunk_choosing({ "view", "diff3" })),
			diff4 = vim.list_extend(vim.list_slice(conflict), hunk_choosing({ "view", "diff4" }, true)),
			diff2 = {
				map("n", "<localleader>?", actions.help({ "view", "diff2" }), "Help"),
			},
			diff1_inline = {
				-- no second window for `:diffget`: splices the old side back in from the
				-- renderer's cached hunks instead
				map(nx, "<localleader>do", actions.diffget_inline, "Take hunk from the old side"),
				map("n", "<localleader>?", actions.help({ "view", "diff1", "diff1_inline" }), "Help"),
			},
			option_panel = panel("option_panel"),
			help_panel = {
				map("n", "<C-q>", actions.close, "Close panel"),
			},
			commit_log_panel = {
				map("n", "<C-q>", actions.close, "Close panel"),
			},
			view = {
				map("n", "<Down>", actions.select_next_entry, "Next file"),
				map("n", "<Up>", actions.select_prev_entry, "Previous file"),
				map("n", "<Right>", jump_hunk(true), "Next diff"),
				map("n", "<Left>", jump_hunk(false), "Previous diff"),
				map("n", "<localleader>s", stage_entry(true), "Stage file"),
				map("n", "<localleader>u", stage_entry(false), "Unstage file"),
				map("n", "gf", actions.goto_file_edit, "Open file in previous tabpage"),
				map("n", "-", toggle_files, "Toggle file panel"),
			},
			file_panel = {
				map("n", "<cr>", actions.select_entry, "Open diff for entry"),
				map("n", "j", actions.next_entry, "Next entry"),
				map("n", "k", actions.prev_entry, "Previous entry"),
				map("n", "s", stage_entry(true), "Stage entry"),
				map("n", "u", stage_entry(false), "Unstage entry"),
				map("n", "S", actions.stage_all, "Stage all"),
				map("n", "U", actions.unstage_all, "Unstage all"),
				map("n", "R", actions.refresh_files, "Refresh"),
				map("n", "<localleader>?", actions.help("file_panel"), "Help"),
			},
			file_history_panel = {
				map("n", "<cr>", actions.select_entry, "Open diff for entry"),
				map("n", "j", actions.next_entry, "Next entry"),
				map("n", "k", actions.prev_entry, "Previous entry"),
				map("n", "y", actions.copy_hash, "Copy commit hash"),
				map("n", "<localleader>?", actions.help("file_history_panel"), "Help"),
			},
		}

		---@type table<string, any>
		local keymaps = { disable_defaults = true }
		for _, ctx in ipairs({
			"view",
			"diff1",
			"diff1_inline",
			"diff2",
			"diff3",
			"diff4",
			"file_panel",
			"file_history_panel",
			"option_panel",
			"help_panel",
			"commit_log_panel",
		}) do
			keymaps[ctx] = vim.list_extend(vim.list_slice(shared), per_context[ctx] or {})
		end

		-- tabpages whose diff window still needs `focus_diff` re-asserted
		---@type table<integer, true>
		local focus_pending = {}

		require("diffview").setup({
			enhanced_diff_hl = true,
			use_icons = true,
			keymaps = keymaps,
			view = {
				-- the only view type that enables the winbar by default
				merge_tool = {
					winbar_info = false,
					layout = "diff3_mixed",
					disable_diagnostics = true,
					focus_diff = true,
				},
				default = {
					layout = "diff2_horizontal",
					focus_diff = true,
				},
				file_history = {
					layout = "diff2_horizontal",
					focus_diff = true,
				},
			},
			file_panel = {
				listing_style = "list",
				win_config = {
					position = "right",
					width = 35,
				},
			},
			hooks = {
				-- `focus_diff` happens inside an async `set_file`, so anything scheduled after it
				-- wins; re-assert it once per opened view
				view_opened = function(view)
					focus_pending[view.tabpage] = true
				end,
				diff_buf_win_enter = function(bufnr, winid)
					-- treesitter-context only updates on its own events: show the context of the
					-- diff buffers right away (no-op while it isn't loaded)
					pcall(vim.api.nvim_exec_autocmds, "BufReadPost", {
						buffer = bufnr,
						group = "treesitter_context_update",
						modeline = false,
					})

					local tabpage = vim.api.nvim_get_current_tabpage()
					if focus_pending[tabpage] then
						focus_pending[tabpage] = nil
						vim.schedule(function()
							-- the *main* window, not whichever side entered first: for a 3-way
							-- layout that's MERGED, not OURS
							local view = require("diffview.lib").get_current_view() --[[@as StandardView?]]
							local main = view and view.cur_layout and view.cur_layout:get_main_win()
							local target = main and main.id or winid
							if vim.api.nvim_win_is_valid(target) then
								vim.api.nvim_set_current_win(target)
							end
						end)
					end
				end,
				view_closed = function(view)
					focus_pending[view.tabpage] = nil
					-- not `require`: that would load it (lze `on_require`)
					local tsc = package.loaded["treesitter-context"]
					if tsc and tsc.enabled() then
						tsc.enable()
					end
				end,
			},
		})
	end,
})

--- Diff the current branch (or the detached HEAD) against a picked branch. The old config
--- picked a worktree through worktrunk, not part of this config: local and remote branches.
local function diff_against_branch()
	local current = vim.system({ "git", "branch", "--show-current" }, { text = true }):wait()
	if current.code ~= 0 then
		vim.notify("diffview: not in a git repository", vim.log.levels.WARN)
		return
	end
	local ours = vim.trim(current.stdout)
	ours = ours ~= "" and ours or "HEAD"

	-- full names: `refs/remotes/origin/HEAD` would shorten to a bare `origin`
	local refs = vim.system({
		"git",
		"for-each-ref",
		"--format=%(refname)",
		"refs/heads",
		"refs/remotes",
	}, { text = true }):wait()
	local branches = {}
	for ref in vim.gsplit(refs.stdout or "", "\n", { trimempty = true }) do
		local name = ref:gsub("^refs/heads/", ""):gsub("^refs/remotes/", "")
		if name ~= ours and not name:match("/HEAD$") then
			branches[#branches + 1] = name
		end
	end

	vim.ui.select(branches, { prompt = "Diff against" }, function(theirs)
		if not theirs then
			return
		end
		-- branch names may contain `%`, `#` and spaces, all expanded by `:cmd`
		vim.cmd("DiffviewOpen " .. vim.fn.fnameescape(ours .. ".." .. theirs))
	end)
end

wk.add({
	{ "<leader>g", group = "git" },
	{ "<leader>gs", "<cmd>DiffviewOpen<cr>", mode = "n", desc = "Current worktree status" },
	{ "<leader>gd", diff_against_branch, mode = "n", desc = "Diff against branch" },
	{ "<leader>gh", "<cmd>DiffviewFileHistory %<cr>", mode = "n", desc = "File history of the buffer" },
	{
		"<leader>gh",
		function()
			-- leave visual mode so that '< and '> point at the current selection
			vim.cmd("normal! " .. vim.keycode("<esc>"))
			vim.cmd(("%d,%dDiffviewFileHistory"):format(vim.fn.line("'<"), vim.fn.line("'>")))
		end,
		mode = "x",
		desc = "File history of the selection",
	},
})
