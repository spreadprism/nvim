-- Completion. Ported from the old config without what this one doesn't have yet: crust's
-- ghost text (<M-l>, the <M-a>/<M-j>/<M-k> crust branches), the git / conventional commits /
-- crust sources. See TODO.md. The database workbench's source when it is in the config. Snippets come from luasnip (plugins/core/editing/luasnip).

local cmp_kinds = {
	Text = "",
	Method = "",
	Function = "",
	Constructor = "",
	Field = "",
	Variable = "",
	Class = "",
	Interface = "",
	Module = "",
	Property = "",
	Unit = "",
	Value = "",
	Enum = "",
	Keyword = "",
	Snippet = "",
	Color = "",
	File = "",
	Reference = "",
	Folder = "",
	EnumMember = "",
	Constant = "",
	Struct = "",
	Event = "",
	Operator = "",
	TypeParameter = "",
	Copilot = "",
}

local base_keymap = {
	["<M-a>"] = {
		function(cmp)
			if cmp.is_visible() then
				return cmp.select_and_accept()
			end
		end,
	},
	["<M-j>"] = { "show", "select_next", "fallback" },
	["<M-k>"] = { "show", "select_prev" },
	["<M-x>"] = { "cancel" },
	["<M-h>"] = {
		function(cmp)
			if cmp.is_visible() then
				cmp.hide()
			else
				cmp.show()
			end
		end,
	},
}

local default = { "snippets", "lsp", "buffer", "path" }

-- Snippets are penalised by default (score_offset -1 vs 0 for lsp), so the `func` keyword
-- outranks the `func` snippet. Prefer the snippet, but only against LSP `Keyword` items:
-- every other LSP item keeps default ranking. Returning nil falls through to the next sort.
---@param a blink.cmp.CompletionItem
---@param b blink.cmp.CompletionItem
---@return boolean?
local function snippets_over_keywords(a, b)
	local keyword_kind = vim.lsp.protocol.CompletionItemKind.Keyword
	if a.source_id == "snippets" and b.kind == keyword_kind then
		return true
	end
	if b.source_id == "snippets" and a.kind == keyword_kind then
		return false
	end
end

-- With the menu open, <M-s> takes the first snippet in the list. Prefers the snippets
-- provider and falls back to any Snippet-kind item, since LSP servers hand those out too.
-- Returning false continues the chain.
---@param cmp blink.cmp.API
---@return boolean
local function accept_first_snippet(cmp)
	if not cmp.is_visible() then
		return false
	end
	local snippet_kind = vim.lsp.protocol.CompletionItemKind.Snippet
	local by_kind
	for idx, item in ipairs(require("blink.cmp").get_items()) do
		if item.source_id == "snippets" then
			cmp.accept({ index = idx })
			return true
		end
		if not by_kind and item.kind == snippet_kind then
			by_kind = idx
		end
	end
	if by_kind then
		cmp.accept({ index = by_kind })
		return true
	end
	return false
end

-- On a choice node, <M-s> opens the vim.ui.select choice picker; otherwise it falls through
-- to the signature help. Returning false continues the chain.
---@return boolean
local function select_choice()
	local ls = package.loaded.luasnip
	if not (ls and ls.choice_active()) then
		return false
	end
	require("luasnip.extras.select_choice")()
	return true
end

lze.load({
	"blink.cmp",
	event = { "InsertEnter", "CmdlineEnter" },
	after = function()
		---@type blink.cmp.Config
		local config = {
			snippets = { preset = "luasnip" },
			fuzzy = {
				sorts = { snippets_over_keywords, "score", "sort_text" },
			},
			sources = {
				default = vim.list_extend({ "lazydev" }, default),
				per_filetype = {
					fyler_finder = { "path", "buffer", "snippets" },
				},
				providers = {
					lazydev = {
						name = "LazyDev",
						enabled = function()
							return vim.bo.filetype == "lua"
						end,
						module = "lazydev.integrations.blink",
						score_offset = 100,
					},
				},
			},
			keymap = vim.tbl_deep_extend("keep", {
				preset = "none",
				["<M-d>"] = { "show_documentation", "hide_documentation" },
				-- menu open: first snippet · on a choice node: choice picker · else: signature
				["<M-s>"] = { accept_first_snippet, select_choice, "show_signature", "hide_signature" },
				-- snippet placeholder jumps
				["<Tab>"] = { "snippet_forward", "fallback" },
				["<S-Tab>"] = { "snippet_backward", "fallback" },
			}, base_keymap),
			signature = {
				enabled = true,
				window = {
					border = "rounded",
					show_documentation = true,
				},
			},
			completion = {
				trigger = {
					-- keep the menu working while sitting in a snippet's insert node
					show_in_snippet = true,
				},
				list = {
					selection = { preselect = true, auto_insert = false },
				},
				accept = {
					auto_brackets = {
						enabled = true,
					},
				},
				documentation = {
					auto_show = true,
					auto_show_delay_ms = 100,
					window = {
						border = "rounded",
					},
				},
				ghost_text = {
					enabled = true,
				},
				menu = {
					border = "rounded",
					auto_show = true,
					scrollbar = false,
					draw = {
						columns = {
							{ "kind_icon", "label", gap = 2 },
							{ "kind" },
						},
						components = {
							kind_icon = {
								text = function(ctx)
									return (cmp_kinds[ctx.kind] or ctx.kind_icon) .. ctx.icon_gap
								end,
							},
							kind = {
								text = function(ctx)
									return "(" .. ctx.kind .. ")"
								end,
								highlight = function()
									return "Comment"
								end,
							},
						},
					},
				},
			},
			cmdline = {
				keymap = vim.tbl_deep_extend("force", base_keymap, {
					["<M-h>"] = {
						function(cmp)
							if cmp.is_ghost_text_visible() or not cmp.is_visible() then
								cmp.show()
							else
								cmp.hide()
							end
						end,
					},
				}),
			},
		}
		-- database (plugins/database): tables / columns of the workbench's connection, in its
		-- editors. Through a stand-in module: blink requires a source's module before asking
		-- whether it is enabled, which would load the workbench on the first completion of any
		-- sql buffer.
		if nixInfo(false, "settings", "cats", "database") then
			package.preload["blink-database"] = function()
				local Source = {}
				Source.__index = Source
				function Source.new()
					return setmetatable({}, Source)
				end
				function Source:source()
					self.real = self.real or require("blink_database").new()
					return self.real
				end
				function Source:enabled()
					return package.loaded.database ~= nil and self:source():enabled()
				end
				function Source:get_trigger_characters()
					return package.loaded.database and self:source():get_trigger_characters() or {}
				end
				function Source:get_completions(context, callback)
					return self:source():get_completions(context, callback)
				end
				return Source
			end
			config.sources.per_filetype.sql = vim.list_extend(vim.deepcopy(config.sources.default), { "database" })
			config.sources.providers.database = {
				name = "database",
				module = "blink-database",
			}
		end
		require("blink.cmp").setup(config)
	end,
})
