# atlas: Jira / GitHub dashboard (issues, pull requests, reviews, pipelines), lazy: lze loads it on
# `:Atlas` (its setup creates the command). <leader>g{i,p,r,P,I,b}. Diffs open in diffview
# (git/diffview). Its HTTP goes through curl, GitHub through `gh` (auth: `gh auth login`): both
# on PATH while enabled. Configured from ./init.lua (order 1000); the providers and their issue
# views come from nix (`nixInfo.info.atlas`), one provider or both:
#
#   atlas.jira = {
#     base_url = "example.atlassian.net";
#     email = "me@example.com";
#     token_file = config.sops.secrets.jira-token.path;   # read when atlas loads, never in the store
#     views = [ { name = "Active"; key = "1"; jql = "assignee = currentUser() ORDER BY updated DESC"; } ];
#     bookmarks."Done" = "assignee = currentUser() AND statusCategory = Done";
#   };
#   atlas.github = {
#     hostname = "github.com";                             # optional: GH_HOST, then github.com
#     views = [ { name = "Assigned"; key = "1"; search = "assignee:@me is:open"; } ];
#   };
#
# A provider is on with its credentials and at least one view; atlas is on with either. Neither:
# nothing is defined (no plugin, no keymaps).
{
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) types mkOption;
    cfg = config.atlas;
    str = description:
      mkOption {
        type = types.nullOr types.str;
        default = null;
        inherit description;
      };
    # the issue views of a provider; `query` is its search field (jql / search)
    views = {
      query,
      layouts,
      extra ? {},
    }:
      mkOption {
        default = [];
        description = "Issue list views, switched with their key. None: the provider is off.";
        type = types.listOf (types.submodule {
          options =
            {
              name = mkOption {
                type = types.str;
                description = "Tab title.";
              };
              key = mkOption {
                type = types.nullOr types.str;
                default = null;
                example = "1";
                description = "Key switching to the view in the dashboard.";
              };
              layout = mkOption {
                type = types.enum layouts;
                default = "plain";
                description = "How the issues are listed.";
              };
              ${query} = mkOption {
                type = types.str;
                description = "Query of the view.";
              };
            }
            // extra;
        });
      };
    bookmarks = example:
      mkOption {
        type = types.attrsOf types.str;
        default = {};
        example.Done = example;
        description = "Extra queries by name, from the dashboard's bookmark picker.";
      };
    # null fields dropped: atlas treats a key as set
    clean = map (lib.filterAttrs (_: v: v != null));

    jira = cfg.jira.base_url != null && cfg.jira.email != null && cfg.jira.token_file != null && cfg.jira.views != [];
    github = cfg.github.views != [];
  in {
    options.atlas = {
      jira = {
        base_url = str "Jira site, e.g. `example.atlassian.net` (https:// is added).";
        email = str "Account email (basic auth).";
        token_file = str ''
          File holding the API token (e.g. a sops secret's `path`), read when atlas loads: the token
          never enters the nix store.
        '';
        views = views {
          query = "jql";
          layouts = ["plain" "compact" "board"];
        };
        bookmarks = bookmarks "assignee = currentUser() AND statusCategory = Done";
      };
      github = {
        hostname = str "GitHub host (null: GH_HOST, then github.com). Auth through `gh`.";
        views = views {
          query = "search";
          layouts = ["plain" "compact"];
          extra.current_repo = mkOption {
            type = types.bool;
            default = false;
            description = "Restrict the search to the current git repository.";
          };
        };
        bookmarks = bookmarks "is:issue is:closed author:@me sort:updated-desc";
      };
    };

    config = lib.mkIf (jira || github) {
      specs.atlas = {
        data = config.nvim-lib.neovimPlugins.atlas;
        lazy = true;
        runtimePkgs = with pkgs; [curl gh];
      };
      info.atlas = {
        # the provider `<leader>gi` opens
        issues_provider =
          if jira
          then "jira"
          else "github";
        providers =
          lib.optionalAttrs jira {jira = {inherit (cfg.jira) base_url email token_file;};}
          // lib.optionalAttrs github {github = lib.filterAttrs (_: v: v != null) {inherit (cfg.github) hostname;};};
        issues =
          lib.optionalAttrs jira {
            jira = {
              views = clean cfg.jira.views;
              bookmarks.items = cfg.jira.bookmarks;
            };
          }
          // lib.optionalAttrs github {
            github = {
              views = clean cfg.github.views;
              bookmarks.items = cfg.github.bookmarks;
            };
          };
      };
      initLua.modules.${config.nvim-lib.moduleName ./.} = {};
    };
  };
}
