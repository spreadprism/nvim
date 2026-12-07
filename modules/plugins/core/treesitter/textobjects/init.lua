-- Treesitter swaps and moves (selection is mini.ai's: plugins/core/editing/mini/ai). The moves
-- repeat with `;` (forward) and `,` (backward). f / F / t / T are hop's (plugins/navigation/hop).
-- Only in buffers with a parser and `textobjects` queries.

-- loaded by the first keymap (`require`) or by mini.ai
lze.load({ "nvim-treesitter-textobjects" })

---@param module string nvim-treesitter-textobjects module
---@param fn string
---@param ... any arguments
local function call(module, fn, ...)
	local args = { ... }
	return function()
		require("nvim-treesitter-textobjects." .. module)[fn](unpack(args))
	end
end

local nxo = { "n", "x", "o" }

wk.add({
	-- swap
	{ "<M-Right>", call("swap", "swap_next", "@parameter.inner"), desc = "Swap with next parameter" },
	{ "<M-Left>", call("swap", "swap_previous", "@parameter.inner"), desc = "Swap with previous parameter" },
	-- move
	{ "]p", call("move", "goto_next_start", "@parameter.inner", "textobjects"), mode = nxo, desc = "Next parameter" },
	{ "[p", call("move", "goto_previous_start", "@parameter.inner", "textobjects"), mode = nxo, desc = "Previous parameter" },
	{ "]f", call("move", "goto_next_start", "@function.outer", "textobjects"), mode = nxo, desc = "Next function" },
	{ "[f", call("move", "goto_previous_start", "@function.outer", "textobjects"), mode = nxo, desc = "Previous function" },
	-- repeat
	{ ";", call("repeatable_move", "repeat_last_move_next"), mode = nxo, desc = "Repeat last move forward" },
	{ ",", call("repeatable_move", "repeat_last_move_previous"), mode = nxo, desc = "Repeat last move backward" },
})
