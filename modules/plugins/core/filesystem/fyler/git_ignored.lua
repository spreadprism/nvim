-- `git_ignored` fyler extension: marks git-ignored entries with `!` and FylerGitIgnored
-- (the built-in `git` extension runs `git status` without `--ignored`, so it never does).
-- Asks `git check-ignore` about the visible entries only, once per repository and refresh.
-- Must be registered before fyler's setup, which looks up every name in `extensions`, and
-- fyler is lazy: ./init.lua fires `User FylerSetupPre` right before setup, once fyler can be
-- required. Enabled there with `git_ignored = { enabled = true }`.

-- directory -> root of the repository containing it
---@type table<string, string>
local roots = {}

---@param path string
---@return string?
local function repo_root(path)
	local dir = vim.fs.dirname(path)
	if not roots[dir] then
		roots[dir] = vim.fs.root(dir, ".git")
	end
	return roots[dir]
end

vim.api.nvim_create_autocmd("User", {
	pattern = "FylerSetupPre",
	once = true,
	callback = function()
		require("fyler.extensions").register({
			name = "git_ignored",
			decorations = {
				provide = function(ctx, emit)
					local by_root = {} ---@type table<string, string[]>
					local ids = {} ---@type table<string, integer>
					for _, entry in ipairs(ctx.entries) do
						local root = repo_root(entry.path)
						if root then
							by_root[root] = by_root[root] or {}
							table.insert(by_root[root], entry.path)
							ids[entry.path] = entry.id
						end
					end

					-- `emit` replaces this extension's cells, so they accumulate across repositories
					local cells = {}
					for root, paths in pairs(by_root) do
						vim.system(
							{ "git", "-C", root, "check-ignore", "-z", "--stdin" },
							{ stdin = table.concat(paths, "\0") .. "\0" },
							vim.schedule_wrap(function(result)
								-- 0: at least one path is ignored, 1: none, 128: error
								if result.code ~= 0 then
									return
								end
								for path in vim.gsplit(result.stdout, "\0", { plain = true }) do
									local id = ids[path]
									if id then
										cells[id] =
											{ chunks = { { "!", "FylerGitIgnored" } }, entry_hl = "FylerGitIgnored" }
									end
								end
								emit(cells)
							end)
						)
					end
				end,
			},
		})
	end,
})
