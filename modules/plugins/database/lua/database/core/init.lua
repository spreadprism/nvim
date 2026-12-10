local M = {}

M.connection = require("database.core.connection")
M.executor = require("database.core.executor")
M.schema = require("database.core.schema")
M.storage = require("database.core.storage")
M.client = require("database.core.client")
M.trace = require("database.core.trace")

return M
