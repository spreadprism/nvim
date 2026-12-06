-- Location: breadcrumb of the window's file (or the directory an explorer shows), from a
-- root down to it:   nvim.nix-wrapper  modules  init.lua
-- The root is the window's cwd when the path is inside it, else `~`, else `/`.
--
-- The whole breadcrumb is one string with its highlights inline (`%#Group#`), built once per
-- (path, root) and cached: a redraw is one buffer name lookup and one table lookup.
-- Highlight groups: `Directory` for folders (icon and name), `Comment` for the separators, the
-- icon provider's group for the file icon, the winbar's own (`%*`) for the last name.
local SEPARATOR = " \u{f460} " -- nf-oct-chevron_right
local DIRECTORY = "\u{f07b}" -- nf-fa-folder

---@type table<string, string> "<path>\n<root>\n<is_dir>" -> statusline string
local cache = {}

-- text shown as is: `%` starts a statusline item
---@param text string
---@return string
local function escape(text)
	return (text:gsub("%%", "%%%%"))
end

---@param icon string
---@param icon_hl string
---@param name string
---@param last boolean the element the window shows
---@return string
local function element(icon, icon_hl, name, last)
	-- a name on the way keeps its icon's color, the last one takes the winbar's own (`%*`)
	return ("%%#%s#%s %s%s"):format(icon_hl, icon, last and "%*" or "", escape(name))
end

---@param path string absolute, no trailing slash
---@param root string an ancestor of `path` (or `path` itself)
---@param is_dir boolean whether `path` is a directory
---@return string
local function build(path, root, is_dir)
	local root_name = root == "/" and "/" or root == vim.env.HOME and "~" or vim.fs.basename(root)
	local parts = { element(DIRECTORY, "Directory", root_name, path == root) }

	-- the names between the root and the path, every one but the last is a directory
	local names = vim.split(path:sub(#root + 1), "/", { plain = true, trimempty = true })
	for i, name in ipairs(names) do
		local last = i == #names
		if last and not is_dir then
			local icon, icon_hl = require("nvim-web-devicons").get_icon(name)
			parts[#parts + 1] = element(icon or "", icon_hl or "Comment", name, true)
		else
			parts[#parts + 1] = element(DIRECTORY, "Directory", name, last)
		end
	end
	return table.concat(parts, "%#Comment#" .. SEPARATOR)
end

--- The path a window shows, whether it is a directory, and the cwd its breadcrumb is
--- relative to.
---@param bufnr integer
---@param win integer
---@return string path, boolean is_dir, string cwd
local function path_of(bufnr, win)
	local filetype = vim.bo[bufnr].filetype
	if filetype == "oil" then
		return require("oil").get_current_dir(bufnr) or "", true, vim.fn.getcwd(win)
	elseif filetype == "fyler_finder" then
		-- fyler `:tcd`s to the directory it shows (`follow_root_dir`), so the window's cwd is
		-- always that directory: the breadcrumb would be its name alone. Use the global cwd.
		return require("fyler").getcwd() or "", true, vim.fn.getcwd(-1, -1)
	end
	return vim.api.nvim_buf_get_name(bufnr), false, vim.fn.getcwd(win)
end

---@param path string
---@param dir string
---@return boolean
local function inside(path, dir)
	return path == dir or vim.startswith(path, dir .. "/")
end

heirline.components.location = {
	---@param self Bar
	init = function(self)
		local path, is_dir, cwd = path_of(self.bufnr, self.win)
		path = path:gsub("/$", "")
		self.location = nil
		if path == "" or path:sub(1, 1) ~= "/" then
			return -- unnamed buffer, or a `scheme://` name
		end

		local root = inside(path, cwd) and cwd or inside(path, vim.env.HOME) and vim.env.HOME or "/"

		local key = path .. "\n" .. root .. "\n" .. tostring(is_dir)
		if not cache[key] then
			cache[key] = build(path, root, is_dir)
		end
		self.location = cache[key]
	end,
	---@param self Bar
	provider = function(self)
		return self.location
	end,
}
