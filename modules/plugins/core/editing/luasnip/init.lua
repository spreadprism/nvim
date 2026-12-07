-- Snippet engine. blink.cmp uses it as its snippets preset (plugins/core/editing/blink/cmp),
-- which also maps <Tab> / <S-Tab> (jumps) and <M-s> (choice picker on a choice node).

-- The active choice node's luasnip, nil when luasnip isn't loaded or no choice is active.
-- Not loaded means no snippet was ever expanded, so a key press must not load it.
local function active_choice()
	local ls = package.loaded.luasnip
	if ls and ls.choice_active() then
		return ls
	end
end

-- <M-1>..<M-9>: jump straight to that choice
local function select_choice(idx)
	return function()
		local ls = active_choice()
		if not ls then
			return
		end
		local ok, err = pcall(function()
			ls.set_choice(idx)
			-- Queued behind luasnip's own pending actions; a plain vim.schedule would run
			-- too early.
			require("luasnip.util.feedkeys").enqueue_action(function()
				local session = require("luasnip.session")
				local buf = vim.api.nvim_get_current_buf()
				-- set_choice already moves the cursor INTO the new choice when it holds an
				-- editable node (e.g. `T` in "(T, error)"). Only move on when it doesn't, which
				-- is when the choice node itself is still current.
				if session.current_nodes[buf] == session.active_choice_nodes[buf] then
					pcall(ls.jump, 1)
				end
			end)
		end)
		if not ok then
			vim.notify(("[luasnip] choice %d: %s"):format(idx, err), vim.log.levels.WARN)
		end
	end
end

local choice_keys = {
	{
		"<M-n>",
		function()
			local ls = active_choice()
			if ls then
				ls.change_choice(1)
			end
		end,
		mode = { "i", "s" },
		desc = "LuaSnip: next choice",
	},
	{
		"<M-p>",
		function()
			local ls = active_choice()
			if ls then
				ls.change_choice(-1)
			end
		end,
		mode = { "i", "s" },
		desc = "LuaSnip: previous choice",
	},
}
for idx = 1, 9 do
	table.insert(choice_keys, {
		("<M-%d>"):format(idx),
		select_choice(idx),
		mode = { "i", "s" },
		desc = "LuaSnip: select choice " .. idx,
	})
end
wk.add(choice_keys)

-- Ghost text listing the available choices while sitting on a choice node.
local function choice_ghost_text()
	local ns = vim.api.nvim_create_namespace("luasnip_choices")
	local marked_buf

	local function close_choices()
		if marked_buf and vim.api.nvim_buf_is_valid(marked_buf) then
			vim.api.nvim_buf_clear_namespace(marked_buf, ns, 0, -1)
		end
		marked_buf = nil
	end

	-- Row of the active choice node itself (0-indexed, as extmarks want). Reading the cursor
	-- instead is unreliable: it has not always landed yet, which put the ghost text a line
	-- off when jumping backwards.
	local function choice_row(buf)
		local node = require("luasnip.session").active_choice_nodes[buf]
		if not node or type(node.get_buf_position) ~= "function" then
			return nil
		end
		local got, from = pcall(node.get_buf_position, node)
		if not got or type(from) ~= "table" then
			return nil
		end
		-- tolerate both `from, to` and `{ from, to }` return shapes
		local row = type(from[1]) == "table" and from[1][1] or from[1]
		return type(row) == "number" and row or nil
	end

	local function show_choices()
		close_choices()
		-- The choice node can be gone by the time this deferred call runs (we may have
		-- jumped away). get_current_choices() *asserts* in that case, so check first.
		local ls = active_choice()
		if not ls then
			return
		end
		local ok, choices = pcall(ls.get_current_choices)
		if not ok or not choices or vim.tbl_isempty(choices) then
			return
		end

		local parts = {}
		for idx, choice in ipairs(choices) do
			-- docstrings may span lines; keep the ghost text on one line
			local text = choice:gsub("%s+", " "):gsub("^%s*(.-)%s*$", "%1")
			table.insert(parts, ("%d. %s"):format(idx, text ~= "" and text or "<empty>"))
		end

		local buf = vim.api.nvim_get_current_buf()
		marked_buf = buf
		pcall(vim.api.nvim_buf_set_extmark, buf, ns, choice_row(buf) or (vim.fn.line(".") - 1), 0, {
			virt_text = { { "  " .. table.concat(parts, "  "), "LuasnipChoice" } },
			virt_text_pos = "eol",
			hl_mode = "combine",
		})
	end

	local group = vim.api.nvim_create_augroup("LuasnipChoicePopup", { clear = true })
	vim.api.nvim_create_autocmd("User", {
		group = group,
		pattern = { "LuasnipChoiceNodeEnter", "LuasnipChangeChoice" },
		callback = function()
			-- Queue behind luasnip's pending cursor movements. vim.schedule alone can run
			-- before the cursor has landed, which puts the ghost text on the previous line
			-- (noticeable when jumping backwards with <S-Tab>).
			require("luasnip.util.feedkeys").enqueue_action(show_choices)
		end,
	})
	vim.api.nvim_create_autocmd("User", {
		group = group,
		pattern = "LuasnipChoiceNodeLeave",
		callback = close_choices,
	})
	vim.api.nvim_create_autocmd({ "InsertLeave", "BufLeave" }, {
		group = group,
		callback = close_choices,
	})
end

-- First insert, or the first `require("luasnip")` (blink.cmp's snippets source, a template).
lze.load({
	"luasnip",
	event = "InsertEnter",
	after = function()
		local ls = require("luasnip")
		ls.setup({
			history = true,
			update_events = { "InsertLeave" },
		})
		-- one file per filetype in ./snippets (`all.lua`: every filetype), each read when a buffer
		-- of its filetype first needs it. The dir is in the nix store: nothing to watch.
		require("luasnip.loaders.from_lua").lazy_load({
			paths = { nixInfo(nil, "info", "luasnip", "snippets") },
			fs_event_providers = { autocmd = false, libuv = false },
		})
		-- markdown-like prompt buffers
		for _, ft in ipairs({ "crust_input", "opencode", "pi-chat-prompt" }) do
			ls.filetype_extend(ft, { "markdown" })
		end
		choice_ghost_text()
	end,
})
