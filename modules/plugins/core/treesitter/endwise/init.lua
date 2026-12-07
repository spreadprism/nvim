-- Loaded on the first InsertEnter. Its own FileType autocmd attaches it to buffers opened from
-- then on; the ones already open are attached here.
lze.load({
	"nvim-treesitter-endwise",
	event = "InsertEnter",
	after = function()
		local endwise = require("nvim-treesitter-endwise")
		for _, buf in ipairs(vim.api.nvim_list_bufs()) do
			local ft = vim.bo[buf].filetype
			if vim.api.nvim_buf_is_loaded(buf) and ft ~= "" then
				-- `is_supported` reads the parser of buffer 0
				vim.api.nvim_buf_call(buf, function()
					if endwise.is_supported(vim.treesitter.language.get_lang(ft)) then
						require("nvim-treesitter.endwise").attach(buf)
					end
				end)
			end
		end
	end,
})
