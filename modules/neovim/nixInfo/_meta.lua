---@meta
---@diagnostic disable: duplicate-doc-field, duplicate-doc-alias, duplicate-set-field
-- (this file is also loaded as its own store copy, a lazydev library: every definition twice)
-- LuaLS type of the `nixInfo` global (./init.lua), a lazydev library triggered by the word
-- `nixInfo` (./default.nix). Never run.

---@class NixInfo
---@overload fun(default: any, ...: string): any the value at that path of the nix table, or `default`
---@field info table<string, any> values set by modules (`info.<key>` in nix)
---@field settings { cats: table<string, boolean>, [string]: any } wrapper settings; `cats.<spec>` = enabled
---@field plugins { start: table<string, string>, lazy: table<string, string> } plugin name -> store path
---@field isNix boolean running the nix-built neovim
---@field get_nix_plugin_path fun(name: string): string? store path of a plugin installed by nix
nixInfo = {}
