-- `symlink` fyler extension: shows where a symlink points, like oil (`name -> target`).
-- The target is the link's raw content (`readlink`), so a relative link stays relative and a
-- broken one is shown too. Only links are looked at: fyler keeps their resolved path in
-- `entry.link`, broken links keep the type "link".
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
					local cells = {}
					for _, entry in ipairs(ctx.entries) do
						if entry.link or entry.type == "link" then
							local target = vim.uv.fs_readlink(entry.path)
							if target then
								local hl = entry.link and "Comment" or "DiagnosticError" -- broken
								cells[entry.id] = { chunks = { { "-> " .. target, hl } } }
							end
						end
					end
					return cells
				end,
			},
		})
	end,
})
