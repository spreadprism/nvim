-- The filetypes puppeteer supports (its plugin/puppeteer-autocmds.lua). Loaded on the first of
-- them; lze then re-fires that FileType, so the plugin's own autocmd sees the buffer.
lze.load({
	"puppeteer",
	ft = {
		"python",
		"lua",
		"javascript",
		"typescript",
		"javascriptreact",
		"typescriptreact",
		"vue",
		"astro",
		"svelte",
	},
})
