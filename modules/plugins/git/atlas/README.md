# atlas

[atlas.nvim](https://github.com/emrearmagan/atlas.nvim) in neonix: Jira and GitHub issues, pull
requests, reviews and pipelines from inside neovim.

The plugin is **off until a provider is configured**. Configure Jira, GitHub or both; with neither,
nothing is added to the config (no plugin, no keymaps).

| Provider | On when                                                  |
| -------- | -------------------------------------------------------- |
| Jira     | `base_url`, `email`, `token_file` and at least one view  |
| GitHub   | at least one view                                        |

## Setup

The options live on the neovim wrapper, in the home-manager / nixos config that installs it:

```nix
{
  wrappers.neovim = {
    enable = true;
    atlas = {
      # ...
    };
  };
}
```

### GitHub

Authentication goes through the GitHub CLI (on PATH while atlas is enabled): run `gh auth login`
once. Nothing secret is set in nix.

```nix
wrappers.neovim.atlas.github = {
  # hostname = "github.company.com";   # default: $GH_HOST, then github.com
  views = [
    { name = "Assigned"; key = "1"; search = "assignee:@me is:open"; }
    { name = "Created"; key = "2"; search = "author:@me is:open"; }
    { name = "Repo"; key = "3"; search = "is:open"; current_repo = true; layout = "compact"; }
  ];
  bookmarks = {
    "Bugs" = "is:issue is:open label:bug";
    "Recently closed" = "is:issue is:closed author:@me sort:updated-desc";
  };
};
```

`search` is a [GitHub search query](https://docs.github.com/en/search-github/searching-on-github/searching-issues-and-pull-requests).

### Jira

Jira needs an [API token](https://id.atlassian.com/manage-profile/security/api-tokens). Give atlas
the **path** of a file holding it, never the token itself: a value set in nix is copied to the
nix store, readable by every user. The file is read when atlas loads (the first `:Atlas` /
`<leader>g` key), not at build time. With [sops-nix](https://github.com/Mic92/sops-nix):

```nix
{config, ...}: {
  sops.secrets.jira-token = {};   # the token alone, on one line

  wrappers.neovim.atlas.jira = {
    base_url = "yourcompany.atlassian.net";   # https:// is added
    email = "you@company.com";
    token_file = config.sops.secrets.jira-token.path;
    views = [
      {
        name = "Active";
        key = "1";
        jql = ''assignee = currentUser() AND status in ("In Progress", Ready) ORDER BY updated DESC'';
      }
      {
        name = "Team";
        key = "2";
        layout = "board";
        jql = ''project = "Platform Engineering" ORDER BY Rank ASC'';
      }
    ];
    bookmarks = {
      "Triage" = ''project = "Platform Engineering" AND status in (IDEAS, Backlog) ORDER BY created DESC'';
      "Done" = "assignee = currentUser() AND statusCategory = Done ORDER BY resolved DESC";
    };
  };
}
```

The secret must be readable by the user running neovim (sops-nix home-manager secrets are; for
a system secret set its `owner`). If the file is missing or empty when atlas loads, Jira is
disabled with a warning and GitHub (if configured) keeps working.

### Both

Set both `atlas.jira` and `atlas.github`: Jira serves the issues, GitHub the pull requests,
reviews and pipelines (and its own issue views with `:Atlas issues github`).

## Options

### `atlas.jira`

| Option       | Type             | Default | Description                                                     |
| ------------ | ---------------- | ------- | --------------------------------------------------------------- |
| `base_url`   | string or null   | `null`  | Jira site, e.g. `yourcompany.atlassian.net`                     |
| `email`      | string or null   | `null`  | Account email (basic auth)                                      |
| `token_file` | string or null   | `null`  | File holding the API token, read when atlas loads               |
| `views`      | list of views    | `[]`    | Issue list tabs (below), `jql` query                            |
| `bookmarks`  | name -> JQL      | `{}`    | Extra queries, from the dashboard's bookmark picker (`J`)       |

### `atlas.github`

| Option      | Type            | Default | Description                                                  |
| ----------- | --------------- | ------- | ------------------------------------------------------------ |
| `hostname`  | string or null  | `null`  | GitHub host; null: `$GH_HOST`, then `github.com`             |
| `views`     | list of views   | `[]`    | Issue list tabs (below), `search` query                      |
| `bookmarks` | name -> search  | `{}`    | Extra queries, from the dashboard's bookmark picker (`S`)    |

### A view

| Field          | Type           | Default   | Description                                                  |
| -------------- | -------------- | --------- | ------------------------------------------------------------ |
| `name`         | string         | required  | Tab title                                                    |
| `key`          | string or null | `null`    | Key switching to the view in the dashboard (`"1"`, `"2"`...) |
| `layout`       | enum           | `"plain"` | Jira: `plain`, `compact`, `board`. GitHub: `plain`, `compact` |
| `jql`          | string         | required  | Jira only: the query                                         |
| `search`       | string         | required  | GitHub only: the query                                       |
| `current_repo` | bool           | `false`   | GitHub only: restrict to the current git repository          |

## Usage

| Key          | Action                                              |
| ------------ | --------------------------------------------------- |
| `<leader>gi` | Issues (Jira when configured, else GitHub)          |
| `<leader>gp` | Pipelines (`:Atlas pipelines .`)                    |
| `<leader>gr` | Review a pull request                               |
| `<leader>gP` | Create a pull request                               |
| `<leader>gI` | Create an issue                                     |
| `<leader>gb` | Browse the repository                               |

Everything else is `:Atlas <subcommand>` (completion lists them). Inside atlas, `<localleader>?`
shows every key; `A` opens the action menu. Issue keys of note: `<CR>` opens the issue panel,
`s` transitions, `<localleader>a` / `r` / `e` / `p` change assignee / reporter / edit / priority
(priority: Jira only). Pull request diffs open in diffview.

## Checking

```vim
:Atlas issues jira     " or github: loads atlas
:checkhealth atlas     " tools, credentials, keys bound twice
```

`:checkhealth atlas` only reports once atlas is loaded (it is lazy).
