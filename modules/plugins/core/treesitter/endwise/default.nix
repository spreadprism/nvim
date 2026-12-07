# nvim-treesitter-endwise: closes blocks (`end`, `fi`, ...) on <CR> in lua, bash, vim, ruby, ...
# from its own `endwise` queries, lazy: lze loads it on InsertEnter. From nixpkgs; works on
# plain vim.treesitter (no nvim-treesitter). Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    specs.nvim-treesitter-endwise = {
      data = pkgs.vimPlugins.nvim-treesitter-endwise;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
