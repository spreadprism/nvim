# Treesitter: parsers + queries from nixpkgs' nvim-treesitter, highlighting started on FileType
# (./init.lua, order 1000). Every grammar nixpkgs has (~320) by default:
#   treesitter.allGrammars = true;            # default
# Turned off, only the declared ones, like the LSP servers:
#   treesitter.grammars = [ "go" "gomod" ];   # nvim-treesitter names, merged from every module
# A language module (`ft/<ft>/default.nix`) adds its own; the ones below are not tied to a
# language module. The `requires` of each (parsers and queries, e.g. typescript -> ecma) are
# added too.
#
# All parsers (`parser/<lang>.so`) and queries (`queries/<lang>/`) are joined into ONE start
# plugin, `treesitter-grammars`: a single runtimepath entry, no `plugin/` file, nothing run at
# startup. They come before $VIMRUNTIME's, so a grammar neovim bundles (lua, vim, vimdoc, c,
# query, markdown) listed here uses nvim-treesitter's parser and queries, which match.
#
# The grammars are not plugins: parsers and queries both come from nixpkgs' nvim-treesitter,
# built and tested together (a parser and its queries must match). The nvim-treesitter plugin
# itself is the pin (main branch), lazy: loaded on the first FileType, for its
# `plugin/` files only (filetype -> parser names like sh -> bash, the query predicates its
# queries use). Its installer commands (`:TSInstall`, ...) are useless here: nix installs.
# Sub-modules: ./context, ./endwise, ./textobjects.
{
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) types mkOption;
    # nixpkgs' nvim-treesitter: only its grammars (parsers + matching queries) are used
    ts = pkgs.vimPlugins.nvim-treesitter;
    cfg = config.treesitter;

    names =
      if cfg.allGrammars
      # query-only languages (ecma, html_tags, ...) too
      then lib.unique (builtins.attrNames ts.grammarPlugins ++ builtins.attrNames ts.queries)
      else lib.unique cfg.grammars;

    # names + everything they require, transitively (a query-only name like `ecma` included)
    requires = n: (ts.builtGrammars.${n}.requires or []) ++ (ts.queries.${n}.requires or []);
    closure = map (e: e.key) (builtins.genericClosure {
      startSet = map (key: {inherit key;}) names;
      operator = e: map (key: {inherit key;}) (requires e.key);
    });

    grammars = pkgs.runCommandLocal "treesitter-grammars" {} ''
      mkdir -p $out/parser $out/queries
      ${lib.concatMapStrings (n:
        lib.optionalString (ts.grammarPlugins ? ${n}) ''
          ln -s ${ts.grammarPlugins.${n}}/parser/* $out/parser/
        ''
        + lib.optionalString (ts.queries ? ${n}) ''
          ln -s ${ts.queries.${n}}/queries/* $out/queries/
        '')
      closure}
    '';
  in {
    options.treesitter = {
      grammars = mkOption {
        type = types.listOf types.str;
        default = [];
        description = "Treesitter grammars (nvim-treesitter names): parser + queries.";
      };
      allGrammars = mkOption {
        type = types.bool;
        default = true;
        description = "Every grammar of nixpkgs' nvim-treesitter; false: only `grammars`.";
      };
    };

    config = {
      treesitter.grammars = [
        "bash"
        "diff"
        "git_config"
        "git_rebase"
        "gitattributes"
        "gitcommit"
        "gitignore"
        "json"
        "just"
        "make"
        "markdown"
        "markdown_inline"
        "nix"
        "query"
        "regex"
        "toml"
        "vim"
        "vimdoc"
        "yaml"
      ];

      specs.treesitter-grammars = {
        data = grammars;
        # no lua: never a LuaLS library
        lazydev.enable = false;
      };
      specs.nvim-treesitter = {
        data = config.nvim-lib.neovimPlugins.nvim-treesitter;
        lazy = true;
      };
      # tokyonight's treesitter highlight groups (`@...`) are on by default
      initLua.modules.${config.nvim-lib.moduleName ./.} = {};
    };
  };
}
