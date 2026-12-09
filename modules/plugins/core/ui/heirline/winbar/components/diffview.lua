-- Diffview side: what the drawn diff window of a diffview (git/diffview) shows, after its path.
--   (main) (feature)        the revs of `:DiffviewOpen main..feature` (<leader>gd), as typed
--   (HEAD) / (a1b2c3d)      a commit without a typed name (<leader>gs, file history)
--   (INDEX)                 the staged version
--   (OURS (main)) ...       the sides of a conflict, with the branch when git knows it
-- Nothing for the working tree (the file itself) and outside a diffview.
--
-- `heirline.diffview.file(win)` is the real path of the file a diff window shows (its buffer is
-- `diffview://<toplevel>/.git/<hash>/<path>`): the location component uses it.
--
-- Never loads diffview: only read once something else required it. A lookup walks the 2 to 4
-- windows of the current layout.

-- conflict stages: 1 = common ancestor, 2 = current, 3 = incoming
local STAGE_LABEL = { [1] = "BASE", [2] = "OURS", [3] = "THEIRS" }

--- The diffview window (and its view) of a window, when it is one of the current layout's.
---@param win integer
---@return Window? window, DiffView? view
local function lookup(win)
	local lib = package.loaded["diffview.lib"]
	local view = lib and lib.get_current_view()
	local layout = view and view.cur_layout
	if not layout then
		return nil
	end
	for _, window in ipairs(layout.windows or {}) do
		if window.id == win then
			return window, view --[[@as DiffView]]
		end
	end
end

--- `ref_names` looks like "HEAD -> main, origin/main": the first real name.
---@param ref_names string?
---@return string?
local function first_ref(ref_names)
	if not ref_names or ref_names == "" then
		return nil
	end
	local name = vim.trim((vim.split(ref_names, ",")[1]:gsub(".*%-> ", "")))
	return name ~= "" and name or nil
end

--- The rev the user typed for a side: `main..feature` / `main...feature` name both sides (`a` is
--- the left one), a single rev only the left one (the right one is the working tree).
---@param view DiffView
---@param symbol string?
---@return string?
local function typed_rev(view, symbol)
	local arg = view.rev_arg
	if type(arg) ~= "string" or arg == "" then
		return nil
	end
	local left, right = arg:match("^(.-)%.%.%.?(.*)$")
	if not left then
		return symbol == "a" and arg or nil
	end
	local side = symbol == "a" and left or right
	return side ~= "" and side or nil
end

---@param window Window
---@param view DiffView
---@return string?
local function label_of(window, view)
	local file = window.file
	local rev = file and file.rev
	if not rev then
		return nil
	end
	local RevType = require("diffview.vcs.rev").RevType

	if rev.type == RevType.STAGE then
		-- a conflict: the stage number says which side
		local label = file.kind == "conflicting" and STAGE_LABEL[rev.stage]
		if not label then
			return "INDEX"
		end
		local ctx = view.merge_ctx
		local side = ctx and ({ BASE = ctx.base, OURS = ctx.ours, THEIRS = ctx.theirs })[label]
		local ref = side and first_ref(side.ref_names)
		return ref and ("%s (%s)"):format(label, ref) or label
	end

	if rev.type == RevType.COMMIT then
		-- the name typed (branch, tag, HEAD~2, ...), else HEAD, else the short hash
		return typed_rev(view, file.symbol) or (rev.track_head and "HEAD") or rev:object_name(7)
	end
	-- LOCAL: the working tree, the file itself
end

heirline.diffview = {
	---@param win integer
	---@return string?
	file = function(win)
		local window = lookup(win)
		return window and window.file and window.file.absolute_path or nil
	end,
}

heirline.components.diffview = {
	---@param self Bar
	condition = function(self)
		local window, view = lookup(self.win)
		self.diff_label = window and view and label_of(window, view) or nil
		return self.diff_label ~= nil
	end,
	---@param self Bar
	provider = function(self)
		return " (" .. self.diff_label:gsub("%%", "%%%%") .. ")"
	end,
	hl = { fg = "purple", italic = true },
}
