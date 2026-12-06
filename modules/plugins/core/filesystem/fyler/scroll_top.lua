-- `scroll_top` fyler extension: when the whole tree fits in the window, keep it scrolled to
-- the top. Otherwise fyler can leave the view scrolled (cursor on the 2nd of 2 entries, the
-- 1st one above the window).
-- A hook only, nothing to enable in ./init.lua. Registered on `User FylerSetupPre` like the
-- other extensions of this dir.

vim.api.nvim_create_autocmd("User", {
	pattern = "FylerSetupPre",
	once = true,
	callback = function()
		require("fyler.extensions").register({
			name = "scroll_top",
			hooks = {
				---@param instance fyler.Finder
				finder_refresh_post = function(instance)
					-- fyler places the cursor right after this hook: act once it is done
					vim.schedule(function()
						local win = instance.win_id
						if not (win and vim.api.nvim_win_is_valid(win)) then
							return
						end
						vim.api.nvim_win_call(win, function()
							if vim.fn.line("$") <= vim.api.nvim_win_get_height(win) and vim.fn.line("w0") > 1 then
								vim.fn.winrestview({ topline = 1 })
							end
						end)
					end)
				end,
			},
		})
	end,
})
