-- `symlink` fyler extension: shows where a symlink points, like oil (`name -> target`).
-- The target is the link's raw content (`readlink`), so a relative link stays relative and a
-- broken one is shown too. Only links are looked at. The entries a decoration gets are slim
-- copies (id, path, name, type: the target's type) without fyler's `link` field, so the full
-- entry is looked up in fyler's store by id: a working link has `link` (its resolved path),
-- a broken one keeps the type "link".
-- Registered on `User FylerSetupPre` like ./git_ignored.lua, enabled in ./init.lua with
-- `symlink = { enabled = true }`.

vim.api.nvim_create_autocmd("User", {
	pattern = "FylerSetupPre",
	once = true,
	callback = function()
		require("fyler.extensions").register({
			name = "symlink",
			decorations = {
				-- always right after the name, whatever `ui.decorations.area` is
				get_area = function()
					return "inline"
				end,
				provide = function(ctx)
					local store = require("fyler.state").store
					local cells = {}
					for _, item in ipairs(ctx.entries) do
						local entry = store[item.id] or item
						if entry.link or entry.type == "link" then
							local target = vim.uv.fs_readlink(item.path)
							if target then
								local hl = entry.link and "Comment" or "DiagnosticError" -- broken
								cells[item.id] = { chunks = { { "-> " .. target, hl } } }
							end
						end
					end
					return cells
				end,
			},
		})
	end,
})
