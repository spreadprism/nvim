-- Neogit: <leader>gg opens the status buffer of the current file's (or the explorer's) repo,
-- <leader>g<localleader><key> opens a popup from anywhere (same keys as inside the status buffer).

-- diffview is not required: only used as the diff viewer when its spec is enabled
local diffview = nixInfo(false, "settings", "cats", "diffview")

--- Open neogit's commit view for a commit-ish (hash, tag, `HEAD~2`, ...).
---
--- `CommitView.new` shells out to `git show` synchronously, so an invalid or unreachable rev
--- would blow up inside the parser: it is verified first and a bad one is reported instead.
--- neogit keeps a single `CommitView.instance`, and opening a second one leaks the previous
--- buffer, so an open view is closed first.
---@param hash string
---@param kind? NeogitWindowKind defaults to neogit's `commit_view.kind`
local function open_commit(hash, kind)
	-- `^{commit}` also rejects refs that resolve to a tree / blob, which the view cannot render
	local rev = vim.system({ "git", "rev-parse", "--verify", "--quiet", hash .. "^{commit}" }):wait()
	if rev.code ~= 0 then
		vim.notify(("neogit: no such commit: %s"):format(hash), vim.log.levels.ERROR)
		return
	end

	local CommitView = require("neogit.buffers.commit_view")
	if CommitView.instance then
		pcall(function()
			CommitView.instance:close()
		end)
	end

	CommitView.new(vim.trim(rev.stdout)):open(kind)
end

lze.load({
	"neogit",
	cmd = "Neogit",
	after = function()
		require("neogit").setup({
			disable_hint = true,
			integrations = {
				snacks = true,
				diffview = diffview,
			},
			diff_viewer = diffview and "diffview" or nil,
			graph_style = "kitty",
			prompt_amend_commit = false,
			use_default_keymaps = false,
			mappings = {
				commit_editor = {
					["<C-q>"] = "Close",
					["<C-a>"] = "Abort",
					["<C-s>"] = "Submit",
					["<Up>"] = "PrevMessage",
					["<Down>"] = "NextMessage",
				},
				commit_editor_I = {
					["<C-s>"] = "Submit",
					["<C-a>"] = "Abort",
				},
				-- `use_default_keymaps = false` resets `mappings` to a fixed set of sections that
				-- omits these, and the modules reading them index the missing table at load time,
				-- so they must be declared explicitly
				commit_view = {
					["a"] = "OpenFileInWorktree",
					["o"] = "OpenCommitLinkInBrowser",
				},
				refs_view = {
					["x"] = "DeleteBranch",
				},
				rebase_editor = {
					["p"] = "Pick",
					["r"] = "Reword",
					["e"] = "Edit",
					["s"] = "Squash",
					["f"] = "Fixup",
					["x"] = "Execute",
					["d"] = "Drop",
					["b"] = "Break",
					["q"] = "Close",
					["<cr>"] = "OpenCommit",
					["gk"] = "MoveUp",
					["gj"] = "MoveDown",
					["<c-c><c-c>"] = "Submit",
					["<C-a>"] = "Abort",
				},
				rebase_editor_I = {
					["<c-c><c-c>"] = "Submit",
					["<C-a>"] = "Abort",
				},
				status = {
					["!"] = "Command",
					["^"] = "CommandHistory",
					["j"] = "MoveDown",
					["k"] = "MoveUp",
					["<C-q>"] = "Close",
					["I"] = "InitRepo",
					["<tab>"] = "Toggle",
					["D"] = "Discard",
					["s"] = "Stage",
					["<M-s>"] = "StageUnstaged",
					["S"] = "StageAll",
					["u"] = "Unstage",
					["U"] = "UnstageStaged",
					["t"] = "Untrack",
					["K"] = "PeekFile",
					["<c-r>"] = "RefreshBuffer",
					-- a function value makes this a neogit *user mapping*, which replaces the
					-- built-in `VSplitOpen`: files keep the vsplit behaviour, but the recent /
					-- unmerged / unpulled commit sections open the commit view
					["<cr>"] = function()
						local status = require("neogit.buffers.status").instance()
						if not status then
							return
						end

						local ui = status.buffer.ui
						local item = ui:get_item_under_cursor()
						if item and item.absolute_path then
							return require("neogit.buffers.status.actions").n_vertical_split_open(status)()
						end

						-- `oid` is only set on commit components
						local oid = ui:get_commit_under_cursor()
						if oid then
							open_commit(oid, "tab")
						end
					end,
					["<s-cr>"] = "TabOpen",
					["<Down>"] = "NextSection",
					["<Up>"] = "PreviousSection",
				},
				popup = {
					["?"] = "HelpPopup",
					["c"] = "CommitPopup",
					["gb"] = "BranchPopup",
					["gB"] = "BisectPopup",
					["gw"] = "WorktreePopup",
					["p"] = "PullPopup",
					["P"] = "PushPopup",
					["f"] = "FetchPopup",
					["r"] = "RebasePopup",
					["m"] = "MergePopup",
					["d"] = "DiffPopup",
					["R"] = "RemotePopup",
					["i"] = "IgnorePopup",
					["x"] = "RevertPopup",
					["X"] = "ResetPopup",
					["T"] = "TagPopup",
					["gl"] = "LogPopup",
					["gs"] = "StashPopup",
					["gc"] = "CherryPickPopup",
				},
			},
		})
	end,
})

--- Status buffer of the repo of the current file, or of the directory fyler shows; the cwd's
--- otherwise. Opened in the last tab.
local function open_status()
	vim.cmd("tablast")
	local path = vim.bo.filetype == "fyler_finder" and require("fyler").getcwd() or vim.fn.expand("%:p:h")
	require("neogit").open({ cwd = vim.fs.root(path ~= "" and path or vim.fn.getcwd(), ".git") })
end

wk.add({
	{ "<leader>g", group = "git" },
	{ "<leader>gg", open_status, mode = "n", desc = "Neogit" },
})
