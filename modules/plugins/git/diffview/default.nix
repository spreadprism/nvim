# diffview (the diffview-plus fork, pinned as `diffview`): working tree / range diffs, file
# history and the 3-way merge tool, with the old config's keymaps (defaults disabled, every
# context mapped from ./init.lua). Neogit uses it as its diff viewer (git/neogit reads this
# spec's cat). Lazy: lze loads it on its `:Diffview*` commands or the first
# `require("diffview")` (the <leader>g keymaps, neogit). Configured from ./init.lua (order 1000).
{
  flake.wrappers.neovim = {config, ...}: {
    # the file panel groups link to `diffAdded`, `DiagnosticSignWarn`, ... and inherit their
    # background: redefined flat (palette names of the colorscheme)
    on_highlights = let
      flat = fg: extra: {inherit fg; bg = "NONE";} // extra;
    in {
      DiffviewFilePanelTitle = flat "blue" {bold = true;};
      DiffviewFilePanelRootPath = flat "blue" {bold = true;};
      DiffviewFilePanelCounter = flat "purple" {bold = true;};
      DiffviewFilePanelFileName = flat "fg" {};
      DiffviewFilePanelSelected = flat "blue1" {};
      DiffviewFilePanelPath = flat "comment" {};
      DiffviewFilePanelInsertions = flat "git.add" {};
      DiffviewFilePanelDeletions = flat "git.delete" {};
      DiffviewFilePanelConflicts = flat "warning" {};
      DiffviewFilePanelMarked = flat "info" {};
      # the per-entry status letters
      DiffviewStatusAdded = flat "git.add" {};
      DiffviewStatusUntracked = flat "git.add" {};
      DiffviewStatusModified = flat "git.change" {};
      DiffviewStatusRenamed = flat "git.change" {};
      DiffviewStatusCopied = flat "git.change" {};
      DiffviewStatusTypeChange = flat "git.change" {};
      DiffviewStatusUnmerged = flat "git.change" {};
      DiffviewStatusUnknown = flat "git.delete" {};
      DiffviewStatusDeleted = flat "git.delete" {};
      DiffviewStatusBroken = flat "git.delete" {};
      DiffviewStatusIgnored = flat "comment" {};
    };
    specs.diffview = {
      data = config.nvim-lib.neovimPlugins.diffview;
      lazy = true;
    };
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
