# LSP servers, configured at build time: no `vim.lsp.config()` at runtime, the config dir gets
# neovim's own `lsp/` runtime files, which `vim.lsp.enable` reads (merged in runtimepath order):
#   lsp/<name>.lua        nvim-lspconfig's default config for the server, copied at build
#   after/lsp/<name>.lua  `lsp.servers.<name>.config`, serialized from nix, wins over the above
# ./init.lua (order 1000) calls `vim.lsp.enable` with the enabled names, and on LspAttach sets
# the buffer's keymaps (gd / gt / gr / gi through snacks, <F2>, <leader>la, <M-a>) and inlay
# hints (outside insert mode); a global `:cd` stops the servers of the previous cwd.
#
# A language module adds its server:
#   lsp.servers.lua_ls = {
#     package = pkgs.lua-language-server;   # put on PATH (optional: null = from the system)
#     config.settings.Lua.hint.enable = false;   # any vim.lsp.Config field, deep merged
#     # functions / raw lua: lib.generators.mkLuaInline "function(client) ... end"
#   };
# A server nvim-lspconfig doesn't know needs `cmd` and `filetypes` in its `config`.
# nvim-lspconfig is only a source of files at build time. A few of its configs `require` it at
# runtime (`lspconfig.util`): only when an enabled one does is the plugin installed (lazy, loaded
# by lze `on_require`). The server packages live on the `lsp` spec (no plugin, only PATH).
{inputs, ...}: {
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) types mkOption;
    lspconfig = config.nvim-lib.neovimPlugins.lspconfig;
    # nvim-lspconfig's files read during evaluation come from the pin's source,
    # fetched at evaluation on any platform, not from the built plugin above:
    # reading a build output would build it mid-evaluation (import from
    # derivation), which fails when evaluating for another platform (a darwin
    # config on linux CI)
    lspconfigSrc = inputs.lspconfig;
    enabled = lib.filterAttrs (_: s: s.enable) config.lsp.servers;
    # nvim-lspconfig's config for a server, null when it has none
    upstream = name: let
      file = "${lspconfigSrc}/lsp/${name}.lua";
    in
      if builtins.pathExists file
      then file
      else null;
    needsLspconfig = lib.any (
      name: let
        file = upstream name;
      in
        file != null && builtins.match ".*require[ (]*['\"]lspconfig.*" (builtins.readFile file) != null
    ) (builtins.attrNames enabled);
  in {
    options.lsp.servers = mkOption {
      default = {};
      description = "LSP servers to enable, by nvim-lspconfig name (`lsp/<name>.lua`).";
      type = types.attrsOf (types.submodule {
        options = {
          enable = mkOption {
            type = types.bool;
            default = true;
            description = "Enable the server (`vim.lsp.enable`).";
          };
          package = mkOption {
            # several modules may give the same package (prettierd: json and typescript)
            type = types.nullOr (types.package // {merge = lib.mergeEqualOption;});
            default = null;
            description = "Package providing the server's command, put on PATH.";
          };
          config = mkOption {
            type = types.attrsOf types.anything;
            default = {};
            description = ''
              `vim.lsp.Config` overrides, deep merged over nvim-lspconfig's defaults. Written to
              `after/lsp/<name>.lua`; use `lib.generators.mkLuaInline` for lua code.
            '';
          };
        };
      });
    };

    config = lib.mkIf (enabled != {}) {
      specs.lsp = {
        data = null;
        runtimePkgs = lib.pipe enabled [
          builtins.attrValues
          (map (s: s.package))
          (lib.filter (p: p != null))
        ];
      };
      specs.lspconfig = lib.mkIf needsLspconfig {
        data = lspconfig;
        lazy = true;
      };

      configFiles = lib.mkMerge (lib.mapAttrsToList (
          name: server:
            lib.optionalAttrs (upstream name != null) {
              "lsp/${name}.lua" = upstream name;
            }
            // lib.optionalAttrs (server.config != {}) {
              "after/lsp/${name}.lua" = pkgs.writeText "${name}.lua" "return ${lib.generators.toLua {} server.config}\n";
            }
        )
        enabled);

      info.lsp.servers = builtins.attrNames enabled;
      # the `lsp` global of a workspace file (plugins/core/workspace)
      workspace.trackers.lsp = ./_workspace.lua;
      # diagnostic underlines in the severity's color (the undercurl takes `fg` when `sp` is
      # unset), purple inlay hints on no background (plugins/core/ui/colorscheme)
      on_highlights = {
        DiagnosticUnderlineError = {
          fg = "error";
          undercurl = true;
        };
        DiagnosticUnderlineWarn = {
          fg = "warning";
          undercurl = true;
        };
        DiagnosticUnderlineInfo = {
          fg = "info";
          undercurl = true;
        };
        DiagnosticDeprecated.fg = "warning";
        DiagnosticInfo.fg = "info";
        LspInlayHint = {
          fg = "purple";
          bg = "NONE";
        };
      };
      initLua.modules.${config.nvim-lib.moduleName ./.} = {};
    };
  };
}
