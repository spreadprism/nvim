# Local overrides for `nvim_dev`: a wrapper module merged into the neovim package
# (packages.neovim-dev, modules/flake/devshell.nix). Not part of the shipped config.
{
  profiler = true;
  colorscheme = "tokyonight";

  # atlas (modules/plugins/git/atlas) is off until a provider is configured: GitHub, through `gh`
  atlas.github.views = [
    {
      name = "Assigned";
      key = "1";
      search = "assignee:@me is:open";
    }
    {
      name = "Created";
      key = "2";
      search = "author:@me is:open";
    }
  ];
}
