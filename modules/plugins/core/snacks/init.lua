-- Picker, vim.ui.input, image. Loaded on the first `require("snacks")` (a picker keymap).
-- No notifier: messages and notifications are noice's (plugins/core/ui/noice).

lze.load({
	"snacks",
	after = function()
		require("snacks").setup({
			image = { enabled = true },
			-- `vim.ui.input` (see the stub below for before snacks is loaded)
			input = { enabled = true },
			---@type snacks.picker.Config
			picker = {
				enabled = true,
				-- `vim.ui.select` is a snacks picker (same stub)
				ui_select = true,
				main = { file = false },
				matcher = { frecency = true },
				win = {
					input = {
						-- a picker opened from a pi.nvim window would inherit its `concealcursor=nvic`,
						-- which pi's winfix takes as its own window and resets (extra sign column)
						wo = { concealcursor = "nvc" },
						keys = {
							["<S-CR>"] = { "tab", mode = { "n", "i" } },
						},
					},
				},
				sources = {
					files = { layout = { preset = "select" } },
					grep = { layout = { preset = "telescope" } },
					lines = { layout = { preset = "ivy_split" } },
					lsp_symbols = { layout = { preset = "right" } },
					lsp_workspace_symbols = { layout = { preset = "telescope" } },
				},
			},
		})
	end,
})

-- snacks only replaces `vim.ui.select` / `vim.ui.input` once it is set up, and it is loaded
-- lazily: until then the first call loads it, then goes to the function it installed.
-- Installed after the first frame: touching `vim.ui` here would `require("vim.ui")` at startup.
vim.api.nvim_create_autocmd("User", {
	pattern = "DeferredUIEnter",
	once = true,
	callback = function()
		for _, name in ipairs({ "select", "input" }) do
			local builtin = vim.ui[name]
			local function lazy(...)
				pcall(require, "snacks")
				if vim.ui[name] == lazy then
					-- snacks didn't take over (not installed, snack off): neovim's own from now on
					vim.ui[name] = builtin
				end
				return vim.ui[name](...)
			end
			-- snacks may already be set up (a picker key pressed before this)
			if not package.loaded.snacks then
				vim.ui[name] = lazy
			end
		end
	end,
})

-- `Snacks.picker.<source>()`; the `require` loads snacks (lze `on_require`)
---@param source string
---@param opts? snacks.picker.Config|fun(): snacks.picker.Config
local function pick(source, opts)
	return function()
		require("snacks").picker[source](type(opts) == "function" and opts() or opts)
	end
end

-- neovim's global cwd: snacks defaults to the window's (`getcwd(0)`, an `:lcd` / `:tcd` one)
local function global_cwd()
	return { cwd = vim.fn.getcwd(-1, -1) }
end

wk.add({
	{ "<leader><leader>", pick("files", global_cwd), mode = "n", desc = "Find files", hidden = true },
	{ "<M-g>", pick("grep"), mode = "n", desc = "Grep project" },
	{ "<M-f>", pick("lines"), mode = "n", desc = "Find in buffer" },
	{ "<leader>f", group = "find" },
	{ "<leader>fm", pick("marks"), mode = "n", desc = "Find marks" },
	{ "<leader>fh", pick("help"), mode = "n", desc = "Help" },
	{ "<leader>fH", pick("highlights"), mode = "n", desc = "Highlights" },
	{ "<leader>fl", pick("resume"), mode = "n", desc = "Last search" },
	{ "<leader>fb", pick("buffers"), mode = "n", desc = "Buffers" },
})
