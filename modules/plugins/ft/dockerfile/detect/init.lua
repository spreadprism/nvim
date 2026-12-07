-- Added on DeferredUIEnter, not at startup: `vim.filetype.add` loads vim.filetype (~2ms
-- before the first frame, for nothing when no file is open). Buffers opened before (files
-- given on the command line) are detected again and fixed if these rules claim them.
vim.api.nvim_create_autocmd("User", {
	pattern = "DeferredUIEnter",
	once = true,
	callback = function()
		vim.filetype.add({
			filename = {
				["compose.yaml"] = "yaml.docker-compose",
				["compose.yml"] = "yaml.docker-compose",
				["docker-compose.yaml"] = "yaml.docker-compose",
				["docker-compose.yml"] = "yaml.docker-compose",
			},
			pattern = {
				["docker%-compose%..*%.ya?ml"] = "yaml.docker-compose",
				["compose%..*%.ya?ml"] = "yaml.docker-compose",
			},
		})
		for _, buf in ipairs(vim.api.nvim_list_bufs()) do
			if vim.api.nvim_buf_is_loaded(buf) and vim.api.nvim_buf_get_name(buf) ~= "" then
				local ft = vim.filetype.match({ buf = buf })
				if ft == "yaml.docker-compose" and vim.bo[buf].filetype ~= ft then
					vim.bo[buf].filetype = ft
				end
			end
		end
	end,
})
