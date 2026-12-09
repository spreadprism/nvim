-- Atlas, the old config's setup, on the current atlas (its keymap schema changed since: the
-- review maps are split into `review.{view,explorer,atlas}`, PR title / description edits are
-- one `edit_pr`, `toggle_description_mode` / `edit_search` moved to `ui`).
--
-- The house style, same as neogit:
--   * a bare letter for anything done constantly (never one that is a motion: `w`, `b`, `h`,
--     `l`, `H`, `L`, `n`, `N`, ...; `h` / `l` stay atlas' board column moves)
--   * `<localleader>` + letter for the verbs that act, submit or edit
--   * `g` + letter only when the first two are exhausted
-- `:checkhealth atlas` reports keys bound twice per scope. `-` toggles the side panel everywhere.
--
-- Highlights: atlas derives its groups from the colorscheme's (Comment, StatusLine, Diagnostic*,
-- ...), with `default = true`: nothing to override any more.

--- One of atlas' own issue actions, with the context the keymap was invoked with: works from
--- the list and the detail panel, both hand `keymaps.issues.custom` their `(context, done)`.
---@param id string
local function action(id)
	return function(ctx, done)
		require("atlas.issues.actions").run(id, ctx, done)
	end
end

--- atlas has no priority action (`edit_issue` only sends summary / description / type /
--- assignee): ask Jira for the values this issue's screen allows and write the field through
--- atlas' client, which carries the configured auth.
---@param ctx AtlasIssueActionContext
---@param done fun(result: table|nil, err: string|nil)
local function change_priority(ctx, done)
	local issue = ctx and ctx.issue
	if not issue or not issue.key then
		return done(nil, "No issue selected")
	end
	local key = issue.key
	local notify = require("atlas.core.notify")

	-- `editmeta`: the values this issue allows, unlike the instance-wide `/priority`
	require("atlas.providers.jira.client").request("GET", ("/issue/%s/editmeta"):format(key), nil, function(meta, err)
		if err then
			return done(nil, err)
		end
		local field = ((meta or {}).fields or {}).priority
		local options = field and field.allowedValues or {}
		if #options == 0 then
			return done(nil, ("%s has no editable priority"):format(key))
		end

		require("atlas.ui.picker").select({
			title = ("Priority for %s"):format(key),
			items = options,
			format_item = function(item)
				return tostring(item.name or item.id)
			end,
			on_select = function(choice)
				if not choice then
					return done(nil, nil) -- cancelled
				end
				notify.loading(("Updating %s..."):format(key))
				require("atlas.issues.providers.jira.api.issues").update_issue(
					key,
					{ priority = { id = choice.id } },
					function(ok, update_err)
						if not ok then
							local message = update_err or "Failed to set priority"
							notify.error(message)
							return done(nil, message)
						end
						notify.success(("%s → %s"):format(key, choice.name or choice.id), { timeout = 1200 })
						-- `issue_key`: the dashboard / panel reloads that row
						done({ issue_key = key }, nil)
					end
				)
			end,
		})
	end, { action = "Fetch priority options", issue_key = key })
end

--- `<CR>` in the issue list: open the detail panel and jump into it (atlas opens it next to the
--- list without the cursor; `-` keeps that). Bookmark / starred rows keep `ui.select`'s run.
local function open_issue()
	local node = require("atlas.issues.ui.dashboard.navigation").current_item()
	if type(node) == "table" and (node.kind == "bookmark" or node.kind == "starred") then
		return require("atlas.issues.ui.dashboard.controller").select_bookmark(node)
	end

	local dashboard = require("atlas.issues.ui.dashboard")
	if require("atlas.issues.ui.detail").is_open() then
		-- `toggle_detail` would close it: re-target it, `select` keeps the dashboard's wiring
		dashboard.select(node)
	else
		dashboard.toggle_detail()
	end

	vim.schedule(function()
		local win = require("atlas.issues.ui.detail.state").win
		if win and vim.api.nvim_win_is_valid(win) then
			vim.api.nvim_set_current_win(win)
		end
	end)
end

-- providers + issue views from nix (./default.nix); the plugin only exists when one is set
local info = nixInfo.info.atlas or {}

--- The providers for atlas: Jira's token read from its file (a sops secret: never in the store).
--- An unreadable file drops Jira, with a warning, instead of failing every request.
---@return AtlasProvidersConfig
local function providers()
	local result = vim.deepcopy(info.providers or {})
	local jira = result.jira
	if jira then
		local ok, lines = pcall(vim.fn.readfile, jira.token_file, "", 1)
		local token = ok and lines[1] and vim.trim(lines[1]) or ""
		jira.token_file = nil
		if token == "" then
			vim.notify(("atlas: no Jira token in %s, Jira disabled"):format(info.providers.jira.token_file), vim.log.levels.WARN)
			result.jira = nil
		else
			jira.token = token
		end
	end
	return result
end

lze.load({
	"atlas",
	cmd = "Atlas",
	after = function()
		---@type AtlasConfig
		local opts = {
			ui = {
				picker = "snacks",
			},
			providers = providers(),
			pulls = {
				git_transport = "ssh",
				default_merge_method = "squash",
				diff = {
					-- any command taking `<base>...<head>`; atlas' overlays know diffview
					open_cmd = "DiffviewOpen",
				},
			},
			issues = info.issues,
			-- merged over atlas' defaults: every action spelled out, the whole surface in one place
			---@type AtlasKeymapsConfig
			keymaps = {
				-- every atlas buffer: the list, the detail tabs, the panels
				ui = {
					-- motion
					next_item = { "j", "<Down>" },
					previous_item = { "k", "<Up>" },
					first_item = "gg",
					last_item = "G",
					next_panel_tab = "<Right>",
					previous_panel_tab = "<Left>",
					-- `]p` / `[p` by default; paging is rare enough for the `g` tier
					next_page = "gn",
					previous_page = "gp",
					-- open / close
					select = "<CR>",
					submit = "<C-s>",
					close = "<C-q>",
					help = "<localleader>?",
					toggle_panel = "-",
					toggle_fold = "za",
					toggle_all_folds = "zA",
					toggle_description_mode = "<localleader>m",
					-- the action menu is the catch-all for everything not bound here
					open_actions = "A",
					show_details = "K",
					search = "f",
					-- drops straight into insert mode on the search / jql line
					edit_search = "i",
					-- same letter as neogit's commit view browser mapping
					open_in_browser = "o",
					-- linked issues / PRs: `l` is a motion
					open_references = "gl",
					comments = {
						-- not `i` too (atlas' default): that is `edit_search`
						add = "a",
						reply = "c",
						edit = "e",
						-- `<localleader>e` edits the issue
						react = "ge",
					},
					delete = "D",
					-- state
					refresh = "r",
					refresh_view = "R",
					-- `s` is the status transition; `*` is the glyph atlas shows in the list
					toggle_star = "*",
					toggle_subscription = "S",
					copy_id = "y",
					copy_url = "Y",
					-- its own scope: `r` / `d` never meet `ui.refresh` / `pulls.open_diff`
					notifications = {
						open = "N",
						mark_read = "r",
						mark_done = "d",
					},
				},
				-- only atlas' builtin picker; `ui.picker = "snacks"` bypasses it
				picker = {
					next_item = { "<Down>", "<C-n>", "<C-j>" },
					previous_item = { "<Up>", "<C-p>", "<C-k>" },
					select = { "<CR>", "<C-s>" },
					toggle = "<Tab>",
					close = { "<C-q>", "<Esc>" },
				},
				issues = {
					-- custom maps are registered last on the dashboard and also in the detail
					-- panel, where the builtin transition / assignee / reporter / edit maps are not
					custom = {
						{ key = "<CR>", desc = "Open issue details", callback = open_issue },
						{ key = "s", desc = "Transition issue", callback = action("transition") },
						{ key = "<localleader>a", desc = "Change assignee", callback = action("assign") },
						{ key = "<localleader>r", desc = "Change reporter", callback = action("reporter") },
						{ key = "<localleader>e", desc = "Edit issue", callback = action("edit_issue") },
						{ key = "<localleader>p", desc = "Change priority", callback = change_priority },
					},
					-- superseded by the `custom` entries above
					transition_issue = false,
					change_assignee = false,
					change_reporter = false,
					edit_issue = false,
					-- `c` is also `ui.comments.reply`: both "write something new"
					create_issue = "c",
				},
				pulls = {
					open_diff = "d",
					-- `c` and `d` are taken, and checkout is a once-per-PR action
					checkout = "gc",
					open_repository = "<localleader>o",
					-- title and description, like `<localleader>e` on an issue
					edit_pr = "<localleader>e",
					-- state filters, grouped like neogit's popups
					filters = {
						open = "<localleader>fo",
						merged = "<localleader>fm",
						declined = "<localleader>fd",
					},
					pipelines = {
						next_job = "<Tab>",
						previous_job = "<S-Tab>",
						show_history = "gh",
						toggle_raw_logs = "gL",
						toggle_auto_refresh = "gr",
					},
					review = {
						show_details = "K",
						-- the verdict: everything that posts to the provider
						approve = "<localleader>a",
						request_changes = "<localleader>r",
						submit_review = "<localleader>v",
						add_task = "<localleader>t",
						comment_templates = "<localleader>c",
						-- write: lowercase adds, uppercase submits
						add_comment = "c",
						submit_comment = "C",
						add_suggestion = "<localleader>s",
						submit_suggestion = "<localleader>S",
						-- local note, never posted
						add_note = "<localleader>n",
						toggle_resolved = "x",
						-- mark the file as reviewed (`-` is the panel toggle)
						toggle_file_reviewed = "m",
						-- annotation walks, same bracket pairs as diffview's `]x` / `[x`
						next_comment = "]c",
						prev_comment = "[c",
						next_note = "]n",
						prev_note = "[n",
						view = {
							-- atlas' cheatsheet inside diffview, whose `<localleader>?` is its help
							external_help = "<localleader>h",
							toggle_review_panel = "gr",
							toggle_detail_panel = "gd",
							toggle_comments = "gh",
						},
						explorer = {
							toggle_commits = "gC",
							next_unreviewed_file = "gu",
							prev_unreviewed_file = "gU",
							find_file = "<localleader>ff",
						},
						-- atlas' own diff viewer (diffview is used instead, see `pulls.diff`)
						atlas = {
							next_file = "<Tab>",
							prev_file = "<S-Tab>",
							toggle_explorer = "-",
							focus_explorer = "<localleader>e",
							next_hunk = "]h",
							prev_hunk = "[h",
							toggle_layout = "t",
							toggle_compact = "gc",
						},
					},
				},
			},
		}
		require("atlas").setup(opts)
	end,
})

wk.add({
	{ "<leader>g", group = "git" },
	{ "<leader>gi", "<cmd>Atlas issues " .. (info.issues_provider or "github") .. "<cr>", desc = "Issues" },
	{ "<leader>gp", "<cmd>Atlas pipelines .<cr>", desc = "Pipelines" },
	{ "<leader>gr", "<cmd>Atlas review<cr>", desc = "Review PR" },
	{ "<leader>gP", "<cmd>Atlas create pr<cr>", desc = "Create PR" },
	{ "<leader>gI", "<cmd>Atlas create issue<cr>", desc = "Create issue" },
	{ "<leader>gb", "<cmd>Atlas browse .<cr>", desc = "Browse repository" },
})
