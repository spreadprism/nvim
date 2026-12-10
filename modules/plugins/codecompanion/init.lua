-- AI chat / inline assistant. Adapter: copilot (the plugin's default); change
-- `interactions.<chat|inline|cmd>.adapter` below, e.g. "anthropic" (ANTHROPIC_API_KEY) or an
-- ACP agent like "claude_code". The action palette uses snacks, completion in the chat uses
-- blink: both are detected by the plugin.

lze.load({
	"codecompanion",
	cmd = {
		"CodeCompanion",
		"CodeCompanionChat",
		"CodeCompanionActions",
		"CodeCompanionCmd",
		"CodeCompanionCLI",
		"CodeCompanionCodeReview",
	},
	after = function()
		require("codecompanion").setup({})
	end,
})

wk.add({
	{ "<leader>a", group = "ai", mode = { "n", "v" } },
	{
		"<leader>aa",
		"<cmd>CodeCompanionActions<cr>",
		mode = { "n", "v" },
		desc = "Actions",
	},
	{
		"<leader>ac",
		"<cmd>CodeCompanionChat Toggle<cr>",
		mode = "n",
		desc = "Toggle chat",
	},
	{
		"<leader>ac",
		"<cmd>CodeCompanionChat Add<cr>",
		mode = "v",
		desc = "Add selection to chat",
	},
	{
		"<leader>ai",
		":CodeCompanion ",
		mode = { "n", "v" },
		desc = "Inline prompt",
	},
})
