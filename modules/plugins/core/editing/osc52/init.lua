-- Over SSH, the system clipboard is the local terminal's: copy through OSC 52 (the terminal,
-- or tmux with `set-clipboard on`, sets it). Paste reads neovim's unnamed register instead of
-- asking the terminal, which many refuse (and neovim then waits up to 10 s for an answer):
-- pasting from the local clipboard is the terminal's paste.
if vim.env.SSH_CLIENT or vim.env.SSH_TTY then
	---@param reg "+"|"*"
	local function copy(reg)
		return function(lines)
			-- like the old osc52 plugin's `trim`: no surrounding blank lines / spaces
			require("vim.ui.clipboard.osc52").copy(reg)({ vim.trim(table.concat(lines, "\n")) })
		end
	end

	local function paste()
		return { vim.split(vim.fn.getreg(""), "\n"), vim.fn.getregtype("") }
	end

	vim.g.clipboard = {
		name = "osc52",
		copy = { ["+"] = copy("+"), ["*"] = copy("*") },
		paste = { ["+"] = paste, ["*"] = paste },
	}
end
