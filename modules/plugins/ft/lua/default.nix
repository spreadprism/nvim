# lua: lua-language-server (lsp config from nvim-lspconfig + the settings below, see
# plugins/diagnostics/lsp), stylua (conform, see plugins/core/editing/conform; it reads the
# project's .stylua.toml), neotest-plenary (neotest: plenary busted specs, run in a headless
# nvim) and the treesitter grammars (plugins/core/treesitter): lua + its injected luadoc / lua
# patterns. The libraries come from lazydev (./lazydev) or a project's
# .luarc.json.
{
  flake.wrappers.neovim = {pkgs, ...}: {
    lsp.servers.lua_ls = {
      package = pkgs.lua-language-server;
      config = {
        root_markers = [
          ".luarc.json"
          ".luarc.jsonc"
          ".luacheckrc"
          ".stylua.toml"
          "stylua.toml"
          "selene.toml"
          "selene.yml"
          ".nvim.lua"
          ".git"
        ];
        settings.Lua = {
          runtime.version = "LuaJIT";
          signatureHelp.enabled = true;
          hint = {
            enable = true;
            paramName = "Literal"; # no inlay hints on function arguments
          };
          diagnostics.disable = ["missing-fields" "different-requires"];
          telemetry.enable = false;
        };
      };
    };
    format.formatters.stylua = {
      package = pkgs.stylua;
      filetypes = ["lua"];
    };
    neotest.adapters.neotest-plenary = {};
    treesitter.grammars = ["lua" "luadoc" "luap"];
  };
}
