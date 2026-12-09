-- Build step (../colorscheme/default.nix): run a colorscheme module's init.lua in a headless
-- neovim, then write every highlight group it defined, the terminal colors and the
-- background to a `colors/<name>.lua` file of plain `nvim_set_hl` calls.
--   nvim --headless --clean -l _compile.lua <out> <name> <scheme init.lua> <info.lua> <plugin dir>
local out, name, init, info_file, plugin = unpack(arg)

vim.opt.rtp:prepend(plugin)

-- `nixInfo(default, "info", ...)` as the scheme's init.lua uses it, with the build's `info`
local root = { info = dofile(info_file) }
_G.nixInfo = setmetatable(root, {
	__call = function(_, default, ...)
		local value = root
		for _, key in ipairs({ ... }) do
			if type(value) ~= "table" then
				return default
			end
			value = value[key]
		end
		if value == nil then
			return default
		end
		return value
	end,
})

dofile(init)

local lines = {
	("-- Generated at build time from the %q colorscheme module (plugins/core/ui/colorscheme)."):format(
		vim.g.colors_name or "?"
	),
	"-- Do not edit: change the scheme's init.lua / options and rebuild.",
	'vim.cmd("highlight clear")',
	("vim.g.colors_name = %q"):format(name),
	("vim.o.background = %q"):format(vim.o.background),
	"vim.o.termguicolors = true",
	"local hl = vim.api.nvim_set_hl",
}

-- every group, links kept as links; sorted for a stable output
local groups = vim.api.nvim_get_hl(0, { link = true })
local names = vim.tbl_keys(groups)
table.sort(names)
local inspect_opts = { newline = " ", indent = "" }
for _, group in ipairs(names) do
	-- empty groups too (e.g. `bg = "NONE"` only): the scheme defined them
	local spec = groups[group]
	local text = next(spec) == nil and "{}" or vim.inspect(spec, inspect_opts)
	lines[#lines + 1] = ("hl(0, %q, %s)"):format(group, text)
end

for i = 0, 15 do
	local color = vim.g["terminal_color_" .. i]
	if color then
		lines[#lines + 1] = ("vim.g.terminal_color_%d = %q"):format(i, color)
	end
end

local file = assert(io.open(out, "w"))
file:write(table.concat(lines, "\n"), "\n")
file:close()
vim.cmd("qall!")
