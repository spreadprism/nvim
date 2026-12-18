# nvim-dap-virtual-text: variable values shown inline while debugging, lazy: loaded when dap is
# (`User DapSetup`, ../dap). Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    specs.nvim-dap-virtual-text = {
      data = config.nvim-lib.neovimPlugins.nvim-dap-virtual-text;
      lazy = true;
    };
    # values like the LSP inlay hints (purple, no background; plugins/diagnostics/lsp), the
    # plugin's defaults (`Comment`, `DiagnosticVirtualText*`) are only `default` links
    on_highlights = {
      NvimDapVirtualText = {
        fg = "purple";
        bg = "NONE";
      };
      # a value changed since the last stop
      NvimDapVirtualTextChanged = {
        fg = "orange";
        bg = "NONE";
      };
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
