# context-socket: a read-only view of the editor for pi (file, cursor, selection, diagnostics,
# buffer contents), served on `$XDG_RUNTIME_DIR/nvim-context/<HERDR_TAB_ID>.sock` from lua
# (`vim.uv` pipe), never neovim's RPC socket. Only inside herdr; started on DeferredUIEnter.
# Protocol and decisions: /PLAN.md ("Context socket for pi"). No plugin.
#   ./init.lua      order 1000: the server, the `last` link (the instance that had focus last)
#   ./_health.lua   `:checkhealth context-socket`: the socket path and whether it is served
{
  flake.wrappers.neovim = {config, ...}: {
    configFiles."lua/context-socket/health.lua" = ./_health.lua;
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
