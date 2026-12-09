---@meta
-- What `dap.config("python", ...)` completes in a `.nvim.lua` (`workspace.dap.types.python`,
-- ./default.nix). Types only: python configurations have no enricher.

---@class dap.PythonConfiguration : workspace.dap.Config
---@field program? string script to run
---@field module? string module to run (`python -m`)
---@field justMyCode? boolean
---@field pythonPath? string default: the active venv's interpreter
