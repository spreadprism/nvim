local devicons = require("nvim-web-devicons")
-- custom icons, from ../_*.nix (see ../default.nix)
local icons = nixInfo.info.icons or {}

-- extension of `name`: the first matching `icons.pattern` entry, else the last `.ext`
---@param name string
---@return string
local function get_ext(name)
	for _, p in ipairs(icons.pattern or {}) do
		if name:find(p[1]) then
			return p[2]
		end
	end
	return name:match("^.*%.(.*)$") or ""
end

-- resolve the extension through the patterns when the caller doesn't give one
local get_icon = devicons.get_icon
---@diagnostic disable-next-line: duplicate-set-field
devicons.get_icon = function(name, ext, opts)
	return get_icon(name, ext or get_ext(name), opts)
end

devicons.setup({
	default = true,
	strict = true,
	override_by_filename = icons.filename,
	override_by_extension = icons.extension,
})
devicons.set_icon_by_filetype(icons.filetype)
