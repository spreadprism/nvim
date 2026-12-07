---@type vim.api.keyset.create_autocmd.callback_args
local args = ...

-- the chart's values.yaml, from helm_ls' root (the chart dir)
local function open_values()
	for _, client in ipairs(vim.lsp.get_clients({ bufnr = args.buf, name = "helm_ls" })) do
		local values = client.root_dir and vim.fs.joinpath(client.root_dir, "values.yaml")
		if values and vim.fn.filereadable(values) == 1 then
			vim.cmd.edit(values)
			return
		end
	end
	vim.notify("values.yaml not found", vim.log.levels.WARN)
end

wk.add({
	{ "<localleader>v", open_values, desc = "Open values.yaml", buffer = args.buf },
})
