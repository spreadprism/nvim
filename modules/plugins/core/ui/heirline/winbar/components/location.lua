-- Location: breadcrumb of the window's file (or the directory an explorer shows), from a
-- root down to it:   nvim.nix-wrapper  modules  init.lua
-- The root is the window's cwd when the path is inside it, else `~`, else `/`.
--
-- The whole breadcrumb is one string with its highlights inline (`%#Group#`), built once per
-- (path, root) and cached: a redraw is one buffer name lookup and one table lookup.
-- Highlight groups: `Directory` for folders (icon and name), `Comment` for the separators, the
-- icon provider's group for the file icon, the winbar's own (`%*`) for the last name.
--
-- <M--> picks a folder of the current window's breadcrumb, hop style: each folder icon is
-- replaced by a letter (`HopNextKey`), and typing it opens fyler rooted there. Any other key
-- cancels. While picking, that window's breadcrumb is built uncached.
local SEPARATOR = " \u{f460} " -- nf-oct-chevron_right
local DIRECTORY = "\u{f07b}" -- nf-fa-folder
-- hint letters, in breadcrumb order (root first)
local HINT_KEYS = "asdfghjklqwertyuiopzxcvbnm"

---@class LocationPick
---@field win integer window whose breadcrumb shows the hints
---@field hints table<string, string> folder path -> its hint letter

---@type LocationPick?
local picking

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
---@param hint? string letter shown instead of the icon (picking)
---@return string
local function element(icon, icon_hl, name, last, hint)
	-- a name on the way keeps its icon's color, the last one takes the winbar's own (`%*`)
	local head = hint and ("%%#HopNextKey#%s%%#%s#"):format(hint, icon_hl) or ("%%#%s#%s"):format(icon_hl, icon)
	return ("%s %s%s"):format(head, last and "%*" or "", escape(name))
end

---@param path string absolute, no trailing slash
---@param root string an ancestor of `path` (or `path` itself)
---@param is_dir boolean whether `path` is a directory
--- The breadcrumb's elements, root first. `dir`: the folder's path (nil for the file).
---@return { name: string, dir: string?, last: boolean }[]
local function elements(path, root, is_dir)
	local root_name = root == "/" and "/" or root == vim.env.HOME and "~" or vim.fs.basename(root)
	local list = { { name = root_name, dir = root, last = path == root } }

	-- the names between the root and the path, every one but the last is a directory
	local names = vim.split(path:sub(#root + 1), "/", { plain = true, trimempty = true })
	local dir = root
	for i, name in ipairs(names) do
		local last = i == #names
		dir = (dir == "/" and "" or dir) .. "/" .. name
		list[#list + 1] = { name = name, dir = (is_dir or not last) and dir or nil, last = last }
	end
	return list
end

---@param path string absolute, no trailing slash
---@param root string an ancestor of `path` (or `path` itself)
---@param is_dir boolean whether `path` is a directory
---@param hints? table<string, string> folder path -> hint letter (picking)
---@return string
local function build(path, root, is_dir, hints)
	local parts = {}
	for _, e in ipairs(elements(path, root, is_dir)) do
		if e.dir then
			parts[#parts + 1] = element(DIRECTORY, "Directory", e.name, e.last, hints and hints[e.dir])
		else
			local icon, icon_hl = require("nvim-web-devicons").get_icon(e.name)
			parts[#parts + 1] = element(icon or "", icon_hl or "Comment", e.name, true)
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
	if filetype == "fyler_finder" then
		-- fyler `:tcd`s to the directory it shows (`follow_root_dir`), so the window's cwd is
		-- always that directory: the breadcrumb would be its name alone. Use the global cwd.
		return require("fyler").getcwd() or "", true, vim.fn.getcwd(-1, -1)
	end
	local name = vim.api.nvim_buf_get_name(bufnr)
	if vim.startswith(name, "diffview://") then
		-- a revision diffview shows (./diffview.lua): the file it is a version of
		name = heirline.diffview.file(win) or name
	end
	return name, false, vim.fn.getcwd(win)
end

---@param path string
---@param dir string
---@return boolean
local function inside(path, dir)
	return path == dir or vim.startswith(path, dir .. "/")
end

--- The breadcrumb of a window: its path, the root it starts at, whether the path is a
--- directory. nil for an unnamed buffer or a `scheme://` name.
---@param bufnr integer
---@param win integer
---@return string? path, string root, boolean is_dir
local function crumb(bufnr, win)
	local path, is_dir, cwd = path_of(bufnr, win)
	path = path:gsub("/$", "")
	if path == "" or path:sub(1, 1) ~= "/" then
		return nil, "", false
	end
	local root = inside(path, cwd) and cwd or inside(path, vim.env.HOME) and vim.env.HOME or "/"
	return path, root, is_dir
end

heirline.components.location = {
	---@param self Bar
	init = function(self)
		local path, root, is_dir = crumb(self.bufnr, self.win)
		self.location = nil
		if not path then
			return
		end

		if picking and picking.win == self.win then
			self.location = build(path, root, is_dir, picking.hints)
			return
		end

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

-- <M-->: a letter on each folder of the current window's breadcrumb, then fyler on the one typed
local function pick_folder()
	local win = vim.api.nvim_get_current_win()
	local path, root, is_dir = crumb(vim.api.nvim_win_get_buf(win), win)
	if not path then
		return
	end

	local hints, by_key, n = {}, {}, 0
	for _, e in ipairs(elements(path, root, is_dir)) do
		-- deeper than #HINT_KEYS folders: the rest get no letter
		if e.dir and n < #HINT_KEYS then
			n = n + 1
			local key = HINT_KEYS:sub(n, n)
			hints[e.dir] = key
			by_key[key] = e.dir
		end
	end

	picking = { win = win, hints = hints }
	-- draw the hints before blocking on the key
	vim.cmd.redrawstatus()
	vim.cmd.redraw()
	local ok, key = pcall(vim.fn.getcharstr)
	picking = nil
	vim.cmd.redrawstatus()

	local dir = ok and by_key[key]
	if dir then
		-- plugins/core/filesystem: `:Fyler` loads it (lze stub command)
		vim.cmd(("Fyler root_path=%s"):format(vim.fn.fnameescape(dir)))
	end
end

wk.add({
	{ "<M-->", pick_folder, mode = "n", desc = "Open a breadcrumb folder in fyler" },
})
