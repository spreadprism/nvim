# worktrunk: git worktrees through the `wt` CLI (worktrunk), the old config's worktrunk.nvim
# rebuilt as part of this config. No plugin.
#   ./init.lua       order 1000: the `worktrunk` global (lazy: its parts are read from the
#                    store on first use), the cache prefetch on DeferredUIEnter, and
#                    <leader>gw pick, gW base, gc / gC create (from base), gm / gM merge
#                    (keep / remove the worktree), gx delete
#   ./_cli.lua       `wt`, the cached `wt list`, the queries
#   ./_actions.lua   switch / create / delete / merge; a switch `:cd`s (workspace, direnv and
#                    the statusline follow through DirChanged), moves the buffers and fires
#                    `User WorktrunkSwitch`
#   ./_buffers.lua   the buffer list follows a switch
#   ./_picker.lua    snacks picker (sigils `@` `^` `-` `pr:N`, <C-d> delete, <C-n> create)
#   ./_meta.lua      LuaLS types of the global (lazydev library on the word `worktrunk`)
# git/diffview's <leader>gd diffs against a worktree picked here.
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    # suffixed to PATH: a `wt` of the user's (same config) wins
    runtimePkgs = [pkgs.worktrunk];
    info.worktrunk.files = {
      cli = "${./_cli.lua}";
      actions = "${./_actions.lua}";
      buffers = "${./_buffers.lua}";
      picker = "${./_picker.lua}";
    };
    # the picker's icon of a branch without a worktree, and its diffstat (never a background)
    on_highlights = {
      WorktrunkUncreated.fg = "blue";
      WorktrunkAdded = {
        fg = "git.add";
        bg = "NONE";
      };
      WorktrunkDeleted = {
        fg = "git.delete";
        bg = "NONE";
      };
    };
    lazydev.libraries = [
      {
        path = "${pkgs.writeTextDir "lua/meta/worktrunk.lua" (builtins.readFile ./_meta.lua)}";
        words = ["worktrunk"];
      }
    ];
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
