-- Keep the buffer that replaced fyler in its window.
--
-- With the `replace` kind fyler lives in a normal window. Its own <CR> closes the finder
-- first, then edits the file. Anything else that shows a buffer in that window (a snacks
-- picker opened from fyler, `:e`, a jump, ...) leaves the fyler buffer behind: fyler notices
-- on BufLeave and, one tick later, runs `close()`, which puts the buffer fyler was opened from
-- (or an empty scratch buffer) back in the window: the file just opened is replaced.
--
-- `close()` restores `_origin_buf_id`. So when another buffer enters fyler's window, that
-- buffer becomes the origin: the restore is then a no-op and fyler only cleans up after itself.
-- BufEnter runs during the buffer switch, before fyler's deferred close.
vim.api.nvim_create_autocmd("BufEnter", {
	group = vim.api.nvim_create_augroup("fyler_keep_buffer", { clear = true }),
	callback = function(ev)
		-- not loaded yet: no finder. No `require`: that would load fyler (lze `on_require`).
		local finder = package.loaded["fyler.finder"]
		if not finder or vim.bo[ev.buf].filetype == "fyler_finder" then
			return
		end
		local instance = finder.instance_get_or_nil()
		if not instance or instance.opts.kind ~= "replace" then
			return
		end
		if instance.win_id ~= vim.api.nvim_get_current_win() or ev.buf == instance.buf_id then
			return
		end
		---@diagnostic disable-next-line: invisible
		instance._origin_buf_id = ev.buf
	end,
})
