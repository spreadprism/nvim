-- Formatting. The formatters and their filetypes come from nix (`format.formatters`, ./default.nix),
-- a workspace file overrides them per filetype (`fmt.<ft> = ...`, ./_workspace.lua).
-- On save: the filetype's own formatters, else the LSP formatter (if an attached client can
-- format); then the "*" ones (trim_whitespace) in both cases. A filetype set to `false`: nothing.

-- the overrides of the workspace file, by filetype: `false` (no formatting) or a list of
-- formatter names (replaces nix's; `{}` = the LSP's). Set by ./_workspace.lua, read on save.
---@type { overrides: table<string, false|string[]> }
local registry = { overrides = {} }
package.loaded["workspace-format"] = registry

lze.load({
	"conform",
	-- the first write loads it; lze re-fires BufWritePre for conform's new `Conform` group, so
	-- that write is formatted too
	event = "BufWritePre",
	cmd = "ConformInfo",
	after = function()
		local format = nixInfo({}, "info", "format")
		local by_ft = format.by_ft or {}

		-- formatters of `key` ("java", "*"): the workspace's override, else nix's; nil when neither
		---@return false|string[]|nil
		local function lookup(key)
			local override = registry.overrides[key]
			if override ~= nil then
				return override
			end
			local list = by_ft[key]
			if list and #list > 0 then
				return list
			end
		end

		-- the filetype's own formatters, like conform's lookup: the whole filetype, then the
		-- parts of a compound one (`a.b`) from the last, then "_"
		---@return false|string[]
		local function ft_formatters(bufnr)
			local ft = vim.bo[bufnr].filetype
			local candidates = { ft }
			local parts = vim.split(ft, ".", { plain = true })
			for i = #parts, 1, -1 do
				candidates[#candidates + 1] = parts[i]
			end
			candidates[#candidates + 1] = "_"
			for _, key in ipairs(candidates) do
				if key ~= "" and key ~= "*" then
					local list = lookup(key)
					if list ~= nil then
						return list
					end
				end
			end
			return {}
		end

		require("conform").setup({
			-- for `:ConformInfo`; what a save runs is resolved below
			formatters_by_ft = by_ft,
			formatters = format.formatters or {},
			-- conform's BufWritePre autocmd. "first": the LSP formatter, then the "*" formatters;
			-- conform skips it when no attached client supports formatting
			format_on_save = function(bufnr)
				local own = ft_formatters(bufnr)
				if own == false then
					return nil
				end
				local names = vim.deepcopy(own)
				for _, name in ipairs(lookup("*") or {}) do
					if not vim.tbl_contains(names, name) then
						names[#names + 1] = name
					end
				end
				return {
					timeout_ms = 1000,
					formatters = names,
					lsp_format = #own > 0 and "never" or "first",
				}
			end,
		})
	end,
})
