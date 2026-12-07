-- Linting on write. The linters and their filetypes come from nix (`lint.linters`, ./default.nix).
local info = nixInfo({}, "info", "lint")

--- Directory the linter should run from.
---
--- The attached language server knows the project root, but it may not have initialised yet
--- (or there may be none at all), so fall back to the usual markers instead of waiting for it.
--- Waiting used to mean a `defer_fn(1000)` that both delayed the diagnostics by a second and
--- ran the whole lint twice.
---@param buf integer
---@return string
local function lint_root(buf)
	for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
		-- servers that attach to every project, whatever its root
		if client.name ~= "copilot" and client.name ~= "ast_grep" and client.root_dir then
			return client.root_dir
		end
	end
	if vim.api.nvim_buf_get_name(buf) ~= "" then
		local root = vim.fs.root(buf, { ".git", ".nvim.lua" })
		if root then
			return root
		end
	end
	return vim.fn.getcwd()
end

--- Merge the nix `config` of each linter into nvim-lint's definition. Some definitions are
--- functions returning the linter (built on use): wrap those. A `config` that is itself a
--- function (`mkLuaInline`) replaces the definition.
---@param linters table<string, lint.Linter|fun():lint.Linter>
local function apply_overrides(linters)
	for name, override in pairs(info.linters or {}) do
		-- checked before indexing `linters[name]`: that `require`s nvim-lint's definition, and
		-- some run processes when loaded (golangcilint: `go env`, ~50ms)
		if type(override) == "function" then
			linters[name] = override
			goto continue
		end
		local base = linters[name]
		if type(base) == "function" then
			linters[name] = function()
				return vim.tbl_deep_extend("force", base(), override)
			end
		else
			linters[name] = vim.tbl_deep_extend("force", base or {}, override)
		end
		::continue::
	end
end

-- Loaded on the first write: lze then re-fires BufWritePost for the `lint_on_save` group
-- created in `after`, so that write is linted too.
lze.load({
	"lint",
	event = "BufWritePost",
	after = function()
		local lint = require("lint")
		local by_ft = vim.deepcopy(info.by_ft or {})
		-- "*" is ours, not nvim-lint's: run on its own after the filetype's linters
		local all = by_ft["*"]
		by_ft["*"] = nil
		lint.linters_by_ft = by_ft
		apply_overrides(lint.linters)

		vim.api.nvim_create_autocmd("BufWritePost", {
			group = vim.api.nvim_create_augroup("lint_on_save", { clear = true }),
			callback = function(args)
				local opts = { cwd = lint_root(args.buf) }
				lint.try_lint(nil, opts)
				if all then
					lint.try_lint(all, opts)
				end
			end,
		})
	end,
})
