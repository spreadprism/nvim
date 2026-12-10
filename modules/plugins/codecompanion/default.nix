# codecompanion: AI chat, inline edits and agents (HTTP / ACP adapters), lazy: lze loads it on
# its `:CodeCompanion*` commands or the first `require("codecompanion")` (the <leader>a keymaps).
# Configured from ./init.lua (order 1000). Needs plenary (core/plenary, lazy, loaded on require)
# and the markdown / markdown_inline / yaml grammars; its blink source registers itself.
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs.codecompanion = {
      data = config.nvim-lib.neovimPlugins.codecompanion;
      lazy = true;
      runtimePkgs = with pkgs; [curl ripgrep file];
    };
    treesitter.grammars = ["markdown" "markdown_inline" "yaml"];
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
