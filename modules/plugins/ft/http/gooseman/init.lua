-- gooseman, with the old config's kulala keymaps.
-- http buffer (they act on the request under the cursor / the file):
--   <localleader>s send        S send all (report + quickfix)
--   <localleader>i copy as curl / grpcurl / websocat (kulala's inspect)
--   <localleader>e pick a request in the project   E environment (gooseman.json)
--   <Down> / <Up> next / previous request (also gooseman's ]r / [r)
--   <C-q> close the response window and quit
-- http buffer and response window (`gooseman://response`, filetype `gooseman`):
--   <localleader>r replay the last request
--   <localleader>x forget the cached named responses and the history
--   <localleader>h headers (fold)   v raw / pretty   b jq filter of the body
--   <localleader>H history   d diff with the previous response   w save the body
-- Response window: <Left> / <Right> older / newer response, <C-q> close (gooseman's own: q, R,
-- yr, o).
-- Every map `require`s gooseman, which loads it (lze `on_require`).
lze.load({
	"gooseman",
	ft = "http",
	cmd = "Honk",
})

---@param args string
local function honk(args)
	return function()
		vim.cmd("Honk" .. args)
	end
end

--- The window showing the response, if any.
---@return integer?
local function response_win()
	local buf = vim.fn.bufnr("gooseman://response")
	local win = buf ~= -1 and vim.fn.bufwinid(buf) or -1
	return win ~= -1 and win or nil
end

-- the headers are a closed fold under the status line, recreated on each render: toggle folding
local function toggle_headers()
	local win = response_win()
	if not win then
		return vim.notify("gooseman: no response shown", vim.log.levels.WARN)
	end
	vim.api.nvim_win_call(win, function()
		vim.cmd("normal! zi")
	end)
end

local function toggle_raw()
	require("gooseman.view").toggle_raw()
end

local function jq_filter()
	vim.ui.input({ prompt = "jq filter (empty: none): " }, function(filter)
		if filter then
			require("gooseman.view").jq(filter)
		end
	end)
end

-- kulala's clear_response_history: the cached named responses (`{{login.body.token}}`, so the
-- next use logs in again) and the history, emptied in place (gooseman keeps the tables)
local function clear()
	local g = require("gooseman")
	for _, t in ipairs({ g.responses, g.history }) do
		for k in pairs(t) do
			t[k] = nil
		end
	end
	vim.notify("gooseman: cached responses and history cleared")
end

--- Show the response `delta` steps away in the history (newest first: +1 is older).
---@param delta integer
local function step(delta)
	return function()
		local view = require("gooseman.view")
		local history = require("gooseman").history
		local shown = view.state and view.state.res
		local index
		for i, entry in ipairs(history) do
			if entry.res == shown then
				index = i
				break
			end
		end
		local entry = index and history[index + delta]
		if not entry then
			return vim.notify("gooseman: no " .. (delta > 0 and "older" or "newer") .. " response", vim.log.levels.INFO)
		end
		local bufnr = vim.fn.bufnr(entry.path)
		view.render(entry.res, { bufnr = bufnr ~= -1 and bufnr or nil, req_text = entry.req_text })
	end
end

---@param flags string `search()` flags
local function jump(flags)
	return function()
		for _ = 1, vim.v.count1 do
			vim.fn.search("^###", flags)
		end
	end
end

local function close_response()
	local win = response_win()
	if win and #vim.api.nvim_tabpage_list_wins(0) > 1 then
		vim.api.nvim_win_close(win, false)
	end
end

vim.api.nvim_create_autocmd("FileType", {
	group = vim.api.nvim_create_augroup("gooseman_keymaps", { clear = true }),
	pattern = { "http", "gooseman" },
	callback = function(args)
		local buf = args.buf
		local http = args.match == "http"
		wk.add({
			{ "<localleader>", group = "http", buffer = buf },
			{ "<localleader>r", honk(" last"), desc = "Replay last request", buffer = buf },
			{ "<localleader>x", clear, desc = "Clear cached responses", buffer = buf },
			{ "<localleader>h", toggle_headers, desc = "Toggle headers", buffer = buf },
			{ "<localleader>v", toggle_raw, desc = "Toggle raw response", buffer = buf },
			{ "<localleader>b", jq_filter, desc = "Filter body (jq)", buffer = buf },
			{ "<localleader>H", honk(" history"), desc = "Response history", buffer = buf },
			{ "<localleader>d", honk(" diff"), desc = "Diff with previous response", buffer = buf },
			{ "<localleader>w", honk(" save"), desc = "Save response body", buffer = buf },
		})
		if http then
			wk.add({
				{ "<localleader>s", honk(""), desc = "Send request", buffer = buf },
				{ "<localleader>S", honk(" all"), desc = "Send all requests", buffer = buf },
				{ "<localleader>i", honk(" curl"), desc = "Copy request as a command", buffer = buf },
				{ "<localleader>e", honk(" pick"), desc = "Pick a request", buffer = buf },
				{ "<localleader>E", honk(" env"), desc = "Select environment", buffer = buf },
				{
					"<C-q>",
					function()
						close_response()
						vim.cmd("quit")
					end,
					desc = "Close response and quit",
					buffer = buf,
				},
				{ "<Down>", jump("W"), desc = "Next request", buffer = buf },
				{ "<Up>", jump("bW"), desc = "Previous request", buffer = buf },
			})
		else
			wk.add({
				{ "<C-q>", "<cmd>close<cr>", desc = "Close response", buffer = buf },
				{ "<Left>", step(1), desc = "Older response", buffer = buf },
				{ "<Right>", step(-1), desc = "Newer response", buffer = buf },
			})
		end
	end,
})
