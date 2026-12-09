lze.load({
	"nvim-dap-virtual-text",
	after = function()
		require("nvim-dap-virtual-text").setup({
			only_first_definition = false,
			virt_text_pos = "inline",
			show_stop_reason = false,
			-- `(value)` inline; long values are shown as `*`
			display_callback = function(variable, _, _, _, options)
				local max = 20
				local value = variable.value
				if #value > max then
					value = "*"
				end
				if options.virt_text_pos == "inline" then
					return "(" .. value .. ")"
				end
				local name = variable.name
				if #name > max - 3 then
					name = name:sub(1, 7) .. "..."
				end
				return name .. " = " .. value
			end,
		})
	end,
})

-- with dap, not before
vim.api.nvim_create_autocmd("User", {
	pattern = "DapSetup",
	once = true,
	callback = function()
		lze.trigger_load("nvim-dap-virtual-text")
	end,
})
