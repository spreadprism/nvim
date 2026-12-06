-- Events the bars rely on, ported from heirline-components' `subscribe_to_events` (its
-- ColorScheme part lives in ./init.lua, next to the colors).
--
-- `vim.t.bufs`: the listed buffers of each tab page, in the order they were first shown, for
-- a buffer list component. `User HeirlineComponentsTablineBuffersUpdated` fires when it changes.
local group = vim.api.nvim_create_augroup("heirline_events", { clear = true })

---@param bufnr integer
---@return boolean
local function is_listed(bufnr)
	return vim.api.nvim_buf_is_valid(bufnr) and vim.bo[bufnr].buflisted
end

local function buffers_updated()
	vim.api.nvim_exec_autocmds("User", { pattern = "HeirlineComponentsTablineBuffersUpdated", modeline = false })
end

--- Add buffers to the current tab's list, dropping the ones that are gone.
---@param new integer[]
local function track(new)
	-- `vim.t.bufs` returns a copy: read, change, write back
	local bufs = vim.tbl_filter(is_listed, vim.t.bufs or {})
	for _, bufnr in ipairs(new) do
		if is_listed(bufnr) and not vim.tbl_contains(bufs, bufnr) then
			bufs[#bufs + 1] = bufnr
		end
	end
	vim.t.bufs = bufs
	buffers_updated()
end

vim.api.nvim_create_autocmd({ "BufAdd", "BufEnter", "TabNewEntered" }, {
	group = group,
	desc = "Track the buffers of the tab page",
	callback = function(args)
		if is_listed(args.buf) then
			track({ args.buf })
		end
	end,
})

-- buffers that exist before any of the events above (files given as arguments)
vim.api.nvim_create_autocmd("UIEnter", {
	group = group,
	desc = "Track the buffers opened at startup",
	callback = function()
		track(vim.api.nvim_list_bufs())
	end,
})

vim.api.nvim_create_autocmd("BufDelete", {
	group = group,
	desc = "Forget a deleted buffer in every tab page",
	callback = function(args)
		local removed = false
		for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
			local bufs = vim.t[tab].bufs
			if bufs and vim.tbl_contains(bufs, args.buf) then
				vim.t[tab].bufs = vim.tbl_filter(function(bufnr)
					return bufnr ~= args.buf
				end, bufs)
				removed = true
			end
		end
		if removed then
			buffers_updated()
		end
		vim.cmd.redrawtabline()
	end,
})

-- not from heirline-components: the terminal was resized (zoom / unzoom), draw the bars again
vim.api.nvim_create_autocmd("VimResized", {
	group = group,
	desc = "Redraw the bars after a resize",
	callback = heirline.redraw,
})
