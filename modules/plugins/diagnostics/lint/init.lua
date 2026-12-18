-- Linting on write. The linters and their filetypes come from nix (`lint.linters`, ./default.nix),
-- a workspace file overrides them per filetype (`lint.<ft> = ...`, ./_workspace.lua).
local info = nixInfo({}, "info", "lint")

-- the overrides of the workspace file, by filetype: `false` (no linting) or a list of linter
-- names (replaces nix's). Set by ./_workspace.lua, read on each write.
---@type { overrides: table<string, false|string[]> }
local registry = { overrides = {} }
package.loaded["workspace-lint"] = registry

--- The workspace's override of the buffer's filetype: the whole filetype, then the parts of a
--- compound one (`a.b`) from the last. nil: none, nix's linters.
---@param ft string
---@return false|string[]|nil
local function override_for(ft)
	local overrides = registry.overrides
	if ft == "" then
		return nil
	end
	if overrides[ft] ~= nil then
		return overrides[ft]
	end
	local parts = vim.split(ft, ".", { plain = true })
	for i = #parts, 1, -1 do
		if overrides[parts[i]] ~= nil then
			return overrides[parts[i]]
		end
	end
end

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
				local buf = args.buf
				local ft = vim.bo[buf].filetype
				local own = override_for(ft)
				local star = registry.overrides["*"]
				if star == nil then
					star = all
				end
				-- what runs: the filetype's linters (or its override), then the "*" ones
				local names = {}
				if own ~= false then
					vim.list_extend(names, own or lint._resolve_linter_by_ft(ft))
					for _, name in ipairs(star or {}) do
						if not vim.tbl_contains(names, name) then
							names[#names + 1] = name
						end
					end
				end
				-- a linter that ran before an override no longer does: drop its diagnostics
				for _, name in ipairs(vim.list_extend(vim.list_extend({}, lint._resolve_linter_by_ft(ft)), all or {})) do
					local ns = not vim.tbl_contains(names, name) and lint.get_namespace(name)
					if ns then
						vim.diagnostic.reset(ns, buf)
					end
				end
				if #names > 0 then
					lint.try_lint(names, { cwd = lint_root(buf) })
				end
			end,
		})
	end,
})
