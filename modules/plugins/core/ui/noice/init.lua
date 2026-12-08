-- Messages that are only noise (substrings). They arrive either as `:echo`-style messages or
-- through `vim.notify` (LSP hover does the latter), so both are skipped.
local skipped = {
	"No information available",
	"Empty hover response",
	"written",
	"No diagnostics found",
	"No results for",
	"No textobject",
	"Hop",
	"cwd",
}

-- servers whose progress is too chatty to show
local quiet_progress = { jdtls = true, basedpyright = true }

-- `:!cmd` output. Neovim 0.11+ sends it as its own message kinds, which none of noice's
-- default routes match: the output was dropped (noice issue #1239).
local shell = { "shell_cmd", "shell_out", "shell_err", "shell_ret" }

---@return NoiceRouteConfig[]
local function routes()
	local list = {}
	for _, msg in ipairs(skipped) do
		for _, event in ipairs({ "msg_show", "notify" }) do
			list[#list + 1] = { filter = { event = event, find = msg }, opts = { skip = true } }
		end
	end
	vim.list_extend(list, {
		{
			filter = {
				event = "lsp",
				kind = "progress",
				cond = function(message)
					return quiet_progress[vim.tbl_get(message.opts, "progress", "client")] == true
				end,
			},
			opts = { skip = true },
		},
		-- long shell output in a split (like `presets.long_message_to_split`), the rest as one
		-- merged notification: command, output and exit code together
		{
			filter = { event = "msg_show", kind = shell, min_height = 20 },
			view = "cmdline_output",
		},
		{
			filter = { event = "msg_show", kind = shell },
			view = "notify",
			opts = { replace = false, merge = true, title = "Shell" },
		},
	})
	return list
end

-- nui: registered only, loaded by noice's `require("nui...")`
lze.load({
	{ "nui" },
	{
		"noice",
		event = "DeferredUIEnter",
		after = function()
			require("noice").setup({
				cmdline = {
					-- the classic cmdline at the bottom, not a popup
					view = "cmdline",
				},
				presets = {
					bottom_search = true, -- a classic bottom cmdline for search
					command_palette = false, -- cmdline and popupmenu not positioned together
					long_message_to_split = true, -- long messages go to a split
					inc_rename = false,
					lsp_doc_border = true, -- border on hover docs and signature help
				},
				-- the runtime checker complains that `vim.lsp.buf.signature_help` was "overwritten
				-- by another plugin" whenever something else wraps it. `:checkhealth noice` still works.
				health = {
					checker = false,
				},
				lsp = {
					progress = {
						enabled = true,
					},
					signature = {
						auto_open = {
							enabled = false,
						},
					},
				},
				views = {
					mini = {
						win_options = {
							winblend = 0,
						},
					},
				},
				routes = routes(),
			})
		end,
	},
})

wk.add({
	{ "<leader>n", group = "notification" },
	{
		"<leader>nd",
		function()
			require("noice").cmd("dismiss")
		end,
		mode = "n",
		desc = "Dismiss",
	},
	{
		"<leader>nl",
		function()
			require("noice").cmd("last")
		end,
		mode = "n",
		desc = "Last",
	},
})
