-- Keep the cursor on entries: in normal mode, landing on a blank line (e.g. the one left
-- at the end of the buffer) jumps back to the nearest entry, above first.
vim.api.nvim_create_autocmd("FileType", {
	pattern = "fyler_finder",
	callback = function(ev)
		vim.api.nvim_create_autocmd("CursorMoved", {
			-- the filetype is set on every open, so replace the previous autocmd
			group = vim.api.nvim_create_augroup("fyler_cursor_rows_" .. ev.buf, { clear = true }),
			buffer = ev.buf,
			callback = function()
				if vim.api.nvim_get_current_line():find("%S") then
					return
				end
				local row = vim.api.nvim_win_get_cursor(0)[1]
				local target = vim.fn.prevnonblank(row)
				if target == 0 then
					target = vim.fn.nextnonblank(row)
				end
				if target == 0 then
					return -- empty directory
				end
				-- same column fyler's `bound_cursor` uses: right after the hidden `/<id> `
				local _, id_end = vim.fn.getline(target):find("/%d+ ")
				vim.api.nvim_win_set_cursor(0, { target, id_end or 0 })
			end,
		})
	end,
})
