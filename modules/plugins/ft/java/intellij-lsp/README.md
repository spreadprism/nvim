# intellij-lsp: license key

JetBrains' IntelliJ language server needs a license to answer requests. The key is
handed to the server through the `INTELLIJ_SERVER_LICENSE` environment variable, which this
module fills from a file you point it to. The key itself never enters the nix store: only the
file's path does, and the file is read when the LSP config loads.

## Pass the key

1. Put the license key in a file, on its first line (surrounding whitespace is trimmed). A sops
   secret is the intended source:

   ```yaml
   # secrets.yaml (sops)
   intellij: XXXXX-XXXXX-XXXXX-XXXXX
   ```

   ```nix
   sops.secrets.intellij = {}; # readable by the user running nvim (owner = ...)
   ```

2. Give its path to the wrapper:

   From the NixOS / home-manager module (`homeModules.neovim`, `wrappers.neovim.enable = true`):

   ```nix
   {config, ...}: {
     wrappers.neovim.intellij_lsp.license.token_file = config.sops.secrets.intellij.path;
   }
   ```

   or in a flake-parts module of this repo / a `.wrap { ... }` of the package:

   ```nix
   flake.wrappers.neovim = {
     intellij_lsp.license.token_file = "/run/secrets/intellij"; # any string path
   };
   ```

That's all: on every start of the server, `lsp/intellij.lua` (./_lsp.lua) reads the file and
starts the server with

```
INTELLIJ_REGION=<intellij_lsp.region>
INTELLIJ_SERVER_LICENSE=<first line of token_file>
```

Rotating the key only needs the file to change, then `:lsp restart intellij` (no rebuild).

## Region

The server also asks for a region consent, `INTELLIJ_REGION`, set from
`intellij_lsp.region` (default `"americas"`; one of `europe`, `africa`, `americas`, `apac`,
`china`, `middle_east`, `oceania`):

```nix
intellij_lsp.region = "europe";
```

## Without a key

When `token_file` is unset, or the file is empty / unreadable (a warning
`intellij: no license key in <path>` is shown once), the variable is not set and the server is
asked to find a license itself, through its `jetbrains/licensing/*` requests:

1. a license already active on the machine (a previous activation, trial or sign-in: shared by
   every JetBrains server) is kept;
2. else auto-discovery: a license server in `JETBRAINS_LICENSE_SERVER`, a Toolbox login, a
   product key file;
3. else the anonymous 30-day trial is started (`intellij: 30-day trial started`). An ended
   trial cannot be restarted: then a key is needed.

## Troubleshooting

| Message | Meaning |
| --- | --- |
| `intellij: no license key in <path>` | `token_file` is set but the file is empty or can't be read (sops not decrypted, wrong owner). |
| `intellij: no license, and the trial did not start. ...` | no key, nothing found, trial refused or expired. |
| `intellij: server exited (7): the license check refused this build` | the key is not valid for this server build. |

Check what the config sees with
`nix eval .#packages.x86_64-linux.neovim.configuration.info.intellij_lsp`
(`license_token_file` is present only when the option is set).
