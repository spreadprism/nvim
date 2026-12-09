# direnv: the env of the cwd's `.envrc` applied to neovim itself (`vim.env`), loaded at startup
# (not headless) and on a global `:cd` (its diff undoes the previous project's), reloaded when
# a file it depends on changes. Saving an allowed `.envrc` allows its new content. No plugin.
# ./init.lua (order 1000): the `direnv` global (`state`, `file`, `error`, `reload`), `User
# DirenvState`, `:DirenvReload` / `:DirenvAllow` / `:DirenvDeny` / `:DirenvInfo`, and
# <leader>we (open it), <localleader>r / t / u in an `.envrc` buffer; `workspace.envrc` = its
# path. The statusline icon is
# plugins/core/ui/heirline/statusline/components/direnv.lua.
# ./_meta.lua types the global for LuaLS (lazydev library on the word `direnv`).
{
  flake.wrappers.neovim = {
    config,
    pkgs,
    ...
  }: {
    # suffixed to PATH: a direnv of the user's (same allow database) wins
    runtimePkgs = [pkgs.direnv];
    lazydev.libraries = [
      {
        path = "${pkgs.writeTextDir "lua/meta/direnv.lua" (builtins.readFile ./_meta.lua)}";
        words = ["direnv"];
      }
    ];
    initLua.modules.${config.nvim-lib.moduleName ./.} = {};
  };
}
