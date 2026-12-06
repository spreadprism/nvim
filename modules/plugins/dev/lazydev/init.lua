-- LuaLS libraries for the plugins of this config, from ./default.nix: each one is added to
-- the workspace once a lua buffer requires it (or matches its words / file names).
lze.load({
	"lazydev",
	for_cat = "lazydev",
	ft = "lua",
	after = function()
		require("lazydev").setup({
			library = nixInfo({}, "info", "lazydev", "library"),
			---@param root_dir string
			enabled = function(root_dir)
				-- explicit choice first (e.g. `vim.g.lazydev_enabled = false` in an exrc)
				if vim.g.lazydev_enabled ~= nil then
					return vim.g.lazydev_enabled
				end
				-- a .luarc.json (this repo: `just luarc`) already sets the libraries, and LuaLS
				-- gives it priority over the settings lazydev sends
				return not vim.uv.fs_stat(root_dir .. "/.luarc.json")
			end,
		})
	end,
})
