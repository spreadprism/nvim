# rust: rust-analyzer (lsp; the old config used rustaceanvim), rustfmt (conform), clippy
# (nvim-lint, `cargo clippy`: cargo comes from the project) and the treesitter grammars.
# A project toolchain wins over these (the wrapper's PATH additions are suffixed).
{
  flake.wrappers.neovim = {pkgs, ...}: {
    lsp.servers.rust_analyzer.package = pkgs.rust-analyzer;
    format.formatters.rustfmt = {
      package = pkgs.rustfmt;
      filetypes = ["rust"];
    };
    lint.linters.clippy = {
      package = pkgs.clippy;
      filetypes = ["rust"];
    };
    treesitter.grammars = ["rust" "toml"];
  };
}
