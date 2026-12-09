# http: `.http` request files (filetype from neovim), sent by gooseman (./gooseman). Only the
# treesitter grammar here: no LSP server, gooseman starts its own in-process one.
{
  flake.wrappers.neovim = {
    treesitter.grammars = ["http"];
  };
}
