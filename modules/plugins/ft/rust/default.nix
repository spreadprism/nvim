# rust: rustfmt (conform), clippy (nvim-lint, `cargo clippy`: cargo comes from the project) and
# the treesitter grammars. rust-analyzer is rustaceanvim's (./rustaceanvim), with its neotest
# adapter; ./init.lua runs on FileType rust (keymaps, see ../default.nix).
# A project toolchain wins over these (the wrapper's PATH additions are suffixed).
{
  flake.wrappers.neovim = {pkgs, ...}: {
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
