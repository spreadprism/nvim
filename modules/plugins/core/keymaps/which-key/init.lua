---@module 'which-key'

-- which-key is lazy (lze, DeferredUIEnter): until then `wk.add` only stores its arguments,
-- they are all applied once which-key is set up. Keymaps therefore exist from DeferredUIEnter on.
local queue = {} ---@type ({ [1]: wk.Spec, [2]: wk.Parse? } | fun())[]
local loaded = false

-- `wk` exists from here on, so every module can call `wk.add` whenever it runs. Any other
-- field (`wk.show`, ...) comes from which-key itself, loading it on first use.
-- Type: ./_meta.lua.
---@type Wk
_G.wk = setmetatable({
	---@param mappings wk.Spec
	---@param opts? wk.Parse
	add = function(mappings, opts)
		if loaded then
			return require("which-key").add(mappings, opts)
		end
		queue[#queue + 1] = { mappings, opts }
	end,
	-- run `fn` once which-key is set up (right away if it is), in order with the queued `add`s:
	-- for code that needs the real `add` (./_workspace.lua)
	---@param fn fun()
	on_load = function(fn)
		if loaded then
			return fn()
		end
		queue[#queue + 1] = fn
	end,
}, {
	__index = function(_, key)
		return require("which-key")[key]
	end,
})

-- First thing on DeferredUIEnter, so the keymaps exist as early as possible. Not lze's `event`:
-- its event handler loads all the specs of an event in table order (`priority` only sorts
-- `lazy = false` specs, see lze's doc), and its autocmds are only created at the flush
-- (end of init.lua), after the DeferredUIEnter autocmds of the modules (lsp, ...). This one
-- is created at order 210, before any other module's, and autocmds run in creation order.
vim.api.nvim_create_autocmd("User", {
	pattern = "DeferredUIEnter",
	once = true,
	callback = function()
		lze.trigger_load("which-key")
	end,
})

lze.load({
	"which-key",
	after = function()
		local which_key = require("which-key")
		which_key.setup({
			win = {
				border = "rounded",
			},
			icons = {
				mappings = false,
			},
			-- no popup while an operator / visual block is pending
			defer = function(ctx)
				if vim.list_contains({ "d", "y", "v" }, ctx.operator) then
					return true
				end
				if vim.list_contains({ "<C-V>", "V" }, ctx.mode) then
					return true
				end
				return false
			end,
			plugins = {
				registers = false,
			},
		})
		loaded = true
		for _, call in ipairs(queue) do
			-- a buffer-local spec (ft/<ft>/init.lua) may target a buffer that is gone by now
			local ok, err
			if type(call) == "function" then
				ok, err = pcall(call)
			else
				ok, err = pcall(which_key.add, call[1], call[2])
			end
			if not ok then
				vim.notify("which-key: " .. tostring(err), vim.log.levels.WARN)
			end
		end
		queue = {}
	end,
})
