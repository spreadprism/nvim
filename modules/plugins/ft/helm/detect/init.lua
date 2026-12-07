-- Added on DeferredUIEnter, not at startup: `vim.filetype.add` loads vim.filetype (~2ms
-- before the first frame, for nothing when no file is open). Buffers opened before (files
-- given on the command line) are detected again and fixed if these rules claim them.

-- A file belongs to a chart when a Chart.yaml is in one of its parent directories.
---@param path string
---@return boolean
local function in_chart(path)
	return vim.fs.root(path, "Chart.yaml") ~= nil
end

local ours = { helm = true, ["yaml.helm-values"] = true }

vim.api.nvim_create_autocmd("User", {
	pattern = "DeferredUIEnter",
	once = true,
	callback = function()
		vim.filetype.add({
			pattern = {
				[".*/templates/.*%.ya?ml"] = function(path)
					return in_chart(path) and "helm" or nil
				end,
				[".*/templates/.*%.tpl"] = "helm",
				[".*/values.*%.ya?ml"] = function(path)
					return in_chart(path) and "yaml.helm-values" or nil
				end,
			},
		})
		for _, buf in ipairs(vim.api.nvim_list_bufs()) do
			if vim.api.nvim_buf_is_loaded(buf) and vim.api.nvim_buf_get_name(buf) ~= "" then
				local ft = vim.filetype.match({ buf = buf })
				if ours[ft] and vim.bo[buf].filetype ~= ft then
					vim.bo[buf].filetype = ft
				end
			end
		end
	end,
})
