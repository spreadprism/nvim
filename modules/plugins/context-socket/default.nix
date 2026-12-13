# context-socket: a read-only view of the editor for pi (file, cursor, selection, diagnostics,
# buffer contents), one socket per neovim on
# `$XDG_RUNTIME_DIR/nvim-context/<session>/<workspace>/<tab>/<pane>.sock` (ids from the `herdr`
# global, ../herdr) from lua (`vim.uv` pipe), never neovim's RPC socket. Only inside a herdr
# pane; started on DeferredUIEnter.
# Protocol and decisions: /PLAN.md ("Context socket for pi"). No plugin.
#   ./init.lua      order 1000: the server, the `last` links (the instance that had focus last,
#                   in its tab and anywhere)
#   ./_health.lua   `:checkhealth context-socket`: the socket path and whether it is served
{
  flake.wrappers.neovim = {config, ...}: {
    configFiles."lua/context-socket/health.lua" = ./_health.lua;
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
