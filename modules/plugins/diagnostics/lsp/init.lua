-- shared symbols, from plugins/core/symbols
local symbols = nixInfo({}, "info", "symbols")

-- plugin
lze.load({ "lspconfig" })

-- keymaps (`:lsp` is built into neovim 0.12, no plugin needed)
wk.add({
	{ "<leader>l", group = "lsp" },
	{ "<leader>li", "<cmd>checkhealth vim.lsp<cr>", mode = "n", desc = "info" },
	{ "<leader>lr", "<cmd>lsp restart<cr>", mode = "n", desc = "restart" },
})

vim.keymap.del("n", "gra")
vim.keymap.del("n", "grn")
vim.keymap.del("n", "gri")
vim.keymap.del("n", "grr")
vim.keymap.del("n", "grt")

-- `gd` / `gt` / `gr` / `gi`: a snacks picker (plugins/core/snacks, loaded by the `require`), or
-- the built-in quickfix one without snacks
---@param source string snacks source
---@param builtin fun() vim.lsp.buf fallback
local function pick(source, builtin)
	if not nixInfo(false, "settings", "cats", "snacks") then
		return builtin
	end
	return function()
		require("snacks").picker[source]()
	end
end

local function diagnostic_float()
	vim.diagnostic.open_float({
		border = "rounded",
		scope = "line",
		prefix = function(_, i, total)
			if total == 1 then
				return "", ""
			end
			return "(" .. i .. "/" .. total .. ") ", ""
		end,
		source = true,
	})
end

local group = vim.api.nvim_create_augroup("lsp_attach", { clear = true })

-- An inlay hint needs the whole package type-checked: on a large workspace the server cannot
-- finish one between keystrokes, so every didChange cancels the in-flight request (gopls:
-- "getting file for InlayHint: context canceled"). Hints are only asked for outside insert mode.
vim.api.nvim_create_autocmd({ "InsertEnter", "InsertLeave" }, {
	group = group,
	callback = function(args)
		if vim.b[args.buf].lsp_inlay_hints then
			vim.lsp.inlay_hint.enable(args.event == "InsertLeave", { bufnr = args.buf })
		end
	end,
})

vim.api.nvim_create_autocmd("LspAttach", {
	group = group,
	callback = function(args)
		local client = vim.lsp.get_client_by_id(args.data.client_id)
		if not client then
			return
		end

		if client:supports_method("textDocument/inlayHint") and not vim.b[args.buf].lsp_inlay_hints then
			vim.b[args.buf].lsp_inlay_hints = true
			vim.lsp.inlay_hint.enable(vim.fn.mode() ~= "i", { bufnr = args.buf })
		end

		wk.add({
			buffer = args.buf,
			{ "gd", pick("lsp_definitions", vim.lsp.buf.definition), mode = { "n", "v" }, desc = "Go to definition" },
			{
				"gt",
				pick("lsp_type_definitions", vim.lsp.buf.type_definition),
				mode = { "n", "v" },
				desc = "Go to type definition",
			},
			{ "gr", pick("lsp_references", vim.lsp.buf.references), mode = { "n", "v" }, desc = "Go to references" },
			{
				"gi",
				pick("lsp_implementations", vim.lsp.buf.implementation),
				mode = { "n", "v" },
				desc = "Go to implementation",
			},
			{ "<F2>", vim.lsp.buf.rename, mode = "n", desc = "Rename" },
			{ "<leader>la", vim.lsp.buf.code_action, mode = { "n", "v" }, desc = "Code actions" },
			{ "<M-a>", diagnostic_float, mode = "n", desc = "Diagnostic float" },
		})
	end,
})

-- A global `:cd` switches workspace: stop the servers rooted in the previous cwd, except those
-- that also cover the new one. DirChanged only reports the new cwd, so the old one is kept
-- (`getcwd()` is absolute already: no `vim.fs` at startup).
local prev_cwd = vim.fn.getcwd()

---@param dir string
---@param root string?
local function is_under(dir, root)
	if not root then
		return false
	end
	root = vim.fs.normalize(root)
	return root == dir or vim.startswith(root, dir .. "/")
end

vim.api.nvim_create_autocmd("DirChanged", {
	group = vim.api.nvim_create_augroup("lsp_dir_changed", { clear = true }),
	desc = "stop language servers rooted in the previous cwd",
	callback = function(args)
		if args.match ~= "global" then
			return
		end
		local old = vim.fs.normalize(prev_cwd)
		local new = vim.fs.normalize(vim.v.event.cwd or vim.fn.getcwd())
		prev_cwd = new
		if old == new then
			return
		end
		for _, client in ipairs(vim.lsp.get_clients()) do
			if is_under(old, client.root_dir) and not is_under(new, client.root_dir) then
				client:stop(true)
			end
		end
	end,
})

-- LSP and diagnostics are set up after the first screen (requiring `vim.lsp` and
-- `vim.diagnostic` costs a few ms of startup). Buffers opened before that still get their
-- server: `vim.lsp.enable` after startup re-runs FileType on every open buffer.
-- (Headless sessions have no UI, so no DeferredUIEnter: no LSP there.)
vim.api.nvim_create_autocmd("User", {
	pattern = "DeferredUIEnter",
	once = true,
	callback = function()
		-- completion capabilities: blink.cmp adds them to `vim.lsp.config("*")` when it loads
		-- (its plugin/ file), which has to happen before the first server starts
		if nixInfo(false, "settings", "cats", "blink.cmp") then
			require("blink.cmp")
		end

		-- lsp configuration
		vim.lsp.config("*", {
			root_markers = { ".nvim.lua", ".git" },
		})
		vim.lsp.enable(nixInfo({}, "info", "lsp", "servers"))

		-- diagnostics config
		vim.diagnostic.config({
			virtual_text = {
				enabled = true,
				prefix = "●",
			},
			update_in_insert = true,
			underline = true,
			severity_sort = true,
			float = {
				border = "rounded",
				header = "",
				prefix = "",
			},
			signs = {
				--support diagnostic severity / diagnostic type name
				text = {
					[vim.diagnostic.severity.ERROR] = symbols.error,
					[vim.diagnostic.severity.WARN] = symbols.warning,
					[vim.diagnostic.severity.HINT] = symbols.hint,
					[vim.diagnostic.severity.INFO] = symbols.info,
				},
			},
		})
		vim.lsp.log.set_level(vim.env.NVIM_LSP_LOG_LEVEL or "OFF")
	end,
})
