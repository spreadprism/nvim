-- set up at startup: `use_as_default_explorer` (default true) replaces netrw, so
-- `nvim <dir>` / `:e <dir>` open in fyler; the BufEnter hook must exist before that buffer
require("fyler").setup({})
