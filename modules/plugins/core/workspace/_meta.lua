---@meta
-- What a workspace file (`.nvim.lua`, plugins/core/workspace) can use on top of the normal API.
-- A LuaLS library for `.nvim.lua` buffers (lazydev), never run. Self-contained: the classes
-- below do not need nvim-dap's types to be loaded.

---@alias WorkspaceState
---| "none" no workspace file in the cwd (at startup with `nvim --workspace`: up to `~`)
---| "untrusted" not trusted: not run, or saved since it was run without having been trusted
---| "running"
---| "failed" it raised an error
---| "loaded" it ran (or is empty: only a root marker)

---@class Workspace
---@field state WorkspaceState `User WorkspaceState` is fired when it changes
---@field root? string directory of the workspace file; nil outside a workspace
---@field file? string the workspace file (`<root>/.nvim.lua`)
---@field loaded boolean the file was run (trusted, not empty)
---@field envrc? string the `.envrc` direnv uses for the cwd, whatever its state (`direnv.state`); set by plugins/core/direnv
---@field reload fun(force?: boolean, up?: boolean) unload the workspace file, then run the one of the cwd (`force`: also when it is the file already loaded; `up`: the nearest one up to `~`, its root becoming the cwd)
---@field core fun(): table the journal and the trackers (`:checkhealth workspace`)
workspace = {}

-- [[ lsp ]]

---@class workspace.Lsp
lsp = vim.lsp

--- `vim.lsp.config`, undone when the workspace file is unloaded: the servers whose config
--- changed are restarted.
---@param name string server name (`lsp/<name>.lua`), or "*" for every server
---@param cfg vim.lsp.Config merged into the server's config
function lsp.config(name, cfg) end

--- `vim.lsp.enable`, undone when the workspace file is unloaded.
---@param name string|string[]
---@param enable? boolean default true
function lsp.enable(name, enable) end

-- [[ dap ]]

--- A debug configuration of the workspace. `type` comes from `dap.config`'s first argument,
--- `request` defaults to "launch" and `cwd` to the workspace root.
---@class workspace.dap.Config
---@field name string shown in the configuration picker
---@field request? "launch"|"attach"
---@field cwd? string
---@field args? string[]
---@field env? table<string, string>
---@field console? "integratedTerminal"|"externalTerminal"|"internalConsole"
---@field preLaunchTask? string overseer task run before the session
---@field postDebugTask? string overseer task run after the session
---@field [string] any anything else the adapter takes

---@class workspace.dap.Go : workspace.dap.Config
---@field program string a main package (its directory or one of its files): built first into `<root>/dist/<profile>/<package>`; or a built binary
---@field mode? "exec"|"debug"|"test"|"remote" default "exec"
---@field outputMode? "remote"
---@field profile? string name of the `dist/` subdirectory, default "dev"
---@field host? string `mode = "remote"`, `request = "attach"`
---@field port? string|integer `mode = "remote"`, `request = "attach"`

---@class workspace.dap.Rust : workspace.dap.Config
---@field pack? string cargo package to build and debug, default: the name of the workspace root
---@field profile? "debug"|"release" default "debug"

---@class workspace.dap.Python : workspace.dap.Config
---@field program? string script to run
---@field module? string module to run (`python -m`)
---@field justMyCode? boolean
---@field pythonPath? string default: the active venv's interpreter

--- nvim-dap, loaded on first use, plus `dap.config`.
---@class workspace.Dap
dap = require("dap")

--- Debug configurations of the workspace, removed when the workspace file is unloaded.
---@overload fun(type: "go", configs: workspace.dap.Go|workspace.dap.Go[])
---@overload fun(type: "rust", configs: workspace.dap.Rust|workspace.dap.Rust[])
---@overload fun(type: "python", configs: workspace.dap.Python|workspace.dap.Python[])
---@param type string adapter name or alias
---@param configs workspace.dap.Config|workspace.dap.Config[]
function dap.config(type, configs) end
