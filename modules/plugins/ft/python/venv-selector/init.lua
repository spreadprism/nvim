-- Python environment picker, on the first python buffer. Its default hook restarts the python
-- LSP servers (basedpyright, ruff) on the selected interpreter; the last venv of a project is
-- reactivated from its cache.

-- statusline (plugins/core/ui/heirline): `basedpyright(venv)`, ruff hidden, like the old config
local statusline = _G.heirline and heirline.lsp

lze.load({
	"venv-selector",
	ft = "python",
	after = function()
		require("venv-selector").setup({
			search = {
				pipx = false,
			},
			options = {
				-- the venv shown next to the server name changed
				on_venv_activate_callback = statusline and statusline.refresh,
			},
		})
	end,
})

if statusline then
	statusline.display.ruff = false
	statusline.display.basedpyright = function(client)
		-- `.venv` -> `venv`; nothing before venv-selector is loaded (it is, in python buffers)
		local venv = package.loaded["venv-selector"] and require("venv-selector").venv()
		if not venv then
			return client.name
		end
		return ("%s(%s)"):format(client.name, (vim.fs.basename(venv):gsub("^%.", "")))
	end
end
