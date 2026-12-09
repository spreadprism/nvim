-- Workspace tracker (plugins/core/workspace): `wk.add` from a workspace file is undone on
-- unload. which-key turns a spec into keymaps itself (`vim.keymap.set`), so its real `add`
-- (`which-key.config`) is run as workspace code: the keymap tracker records each keymap (and
-- puts back the mapping it replaced). Here only the descriptions / groups which-key keeps are
-- removed.
--
-- which-key starts in two steps: `setup` (./init.lua, DeferredUIEnter), then, scheduled, it
-- applies the specs queued so far. The workspace's spec is applied after that, so that it wins
-- over the config's own keymaps. A spec still waiting when the file is unloaded is cancelled.
---@param ws WorkspaceTracker
return function(ws)
	ws.patch(wk, "add", function(orig)
		return function(mappings, opts)
			if not ws.is_workspace() then
				return orig(mappings, opts)
			end
			local cancelled = false
			---@type table<table, true>? which-key's entries for this spec
			local added
			-- which-key starts on the tick after its setup: 2s is far more than it needs
			local attempts = 200

			local function apply()
				if cancelled then
					return
				end
				local Config = require("which-key.config")
				if not Config.loaded then
					attempts = attempts - 1
					if attempts > 0 then
						vim.defer_fn(apply, 10)
					end
					return
				end
				local first = #Config.mappings + 1
				ws.as_workspace(Config.add, mappings, opts)
				added = {}
				for i = first, #Config.mappings do
					added[Config.mappings[i]] = true
				end
			end
			wk.on_load(apply)

			ws.undo(function()
				cancelled = true
				if not added then
					return
				end
				local Config = require("which-key.config")
				local kept = vim.tbl_filter(function(mapping)
					return not added[mapping]
				end, Config.mappings)
				-- in place: which-key holds on to the table
				for i = #Config.mappings, 1, -1 do
					Config.mappings[i] = nil
				end
				for i, mapping in ipairs(kept) do
					mapping.idx = i
					Config.mappings[i] = mapping
				end
				pcall(function()
					require("which-key.buf").clear()
				end)
			end)
		end
	end)
end
