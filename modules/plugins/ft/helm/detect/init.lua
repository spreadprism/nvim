-- A file belongs to a chart when a Chart.yaml is in one of its parent directories.
---@param path string
---@return boolean
local function in_chart(path)
	return vim.fs.root(path, "Chart.yaml") ~= nil
end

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
