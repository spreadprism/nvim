-- Explorer agnostic keymaps. The selected explorer (./<name>/default.nix) implements each
-- feature by setting `info.filesystem_<feature>` to an ex command, `%s` = the directory.
-- A feature the explorer does not set errors when its keymap is used.

wk.add({
	{
		"-",
		function()
			local ok, err = pcall(function()
				local name = vim.api.nvim_buf_get_name(0)
				-- unnamed or non-file buffers (terminal, explorer, ...) fall back to the cwd
				local dir = (name == "" or vim.bo.buftype ~= "") and vim.fn.getcwd() or vim.fn.fnamemodify(name, ":p:h")
				vim.cmd(nixInfo.info.filesystem_dir_buffer:format(vim.fn.fnameescape(dir)))
			end)
			if not ok then
				vim.notify("filesystem: open buffer dir failed: " .. err, vim.log.levels.ERROR)
			end
		end,
		mode = "n",
		desc = "Open filesystem",
	},
	{
		"_",
		function()
			local ok, err = pcall(function()
				vim.cmd(nixInfo.info.filesystem_dir_cwd:format(vim.fn.fnameescape(vim.fn.getcwd())))
			end)
			if not ok then
				vim.notify("filesystem: open cwd failed: " .. err, vim.log.levels.ERROR)
			end
		end,
		mode = "n",
		desc = "Open current working directory",
	},
})
