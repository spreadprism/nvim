-- Tasks (overseer): an icon, orange while a task runs, green / red for 3s after one finishes,
-- grey otherwise.
--
-- Never loads overseer. Overseer fires `User OverseerListUpdate` whenever its task list
-- changes (task created, status change, disposed): the state is computed there, the component
-- only reads it. The last result is remembered because finished tasks are usually disposed
-- right away, which would make the result color disappear instantly.
local SYMBOL = "󱁤"
-- how long a finished task keeps coloring the icon
local RESULT_TIMEOUT_MS = 3000

-- statuses that are a final result worth showing
local results = { SUCCESS = true, FAILURE = true, CANCELED = true }

local running = false
---@type { status: string, at: integer }?
local recent
---@type table<integer, string> last status seen per task id, to detect transitions
local seen = {}
---@type uv.uv_timer_t?
local expire

vim.api.nvim_create_autocmd("User", {
	group = vim.api.nvim_create_augroup("statusline_overseer", { clear = true }),
	pattern = "OverseerListUpdate",
	callback = function()
		if not package.loaded.overseer then
			return
		end
		running = false
		local alive = {}
		for _, task in ipairs(require("overseer").list_tasks({ include_ephemeral = true })) do
			alive[task.id] = true
			running = running or task.status == "RUNNING"
			if seen[task.id] ~= task.status and results[task.status] then
				recent = { status = task.status, at = vim.uv.now() }
				-- back to grey once the result has been shown long enough
				if expire and not expire:is_closing() then
					expire:stop()
					expire:close()
				end
				expire = vim.defer_fn(heirline.redraw, RESULT_TIMEOUT_MS)
			end
			seen[task.id] = task.status
		end
		for id in pairs(seen) do
			if not alive[id] then
				seen[id] = nil
			end
		end
		heirline.redraw()
	end,
})

local colors = { RUNNING = "orange", SUCCESS = "green", FAILURE = "red" }

heirline.components.overseer = {
	---@param self Bar
	init = function(self)
		if running then
			self.status = "RUNNING"
		elseif recent and vim.uv.now() - recent.at < RESULT_TIMEOUT_MS then
			self.status = recent.status
		else
			self.status = nil
		end
	end,
	provider = SYMBOL,
	---@param self Bar
	hl = function(self)
		local color = colors[self.status]
		return color and { fg = color } or "Comment"
	end,
}
