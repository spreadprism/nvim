# nix: nixd (lsp; nixpkgs and NixOS options from the nixpkgs this config is built with),
# alejandra (conform). The treesitter grammar is in plugins/core/treesitter's base list.
{
  flake.wrappers.neovim = {pkgs, ...}: {
    lsp.servers.nixd = {
      package = pkgs.nixd;
      config.settings.nixd = {
        nixpkgs.expr = "import ${pkgs.path} { }";
        options.nixos.expr = ''(import ${pkgs.path}/nixos/lib/eval-config.nix { system = "${pkgs.stdenv.hostPlatform.system}"; modules = [ ]; }).options'';
        formatting.command = ["alejandra"];
        diagnostic.suppress = ["sema-escaping-with"];
      };
    };
    format.formatters.alejandra = {
      package = pkgs.alejandra;
      filetypes = ["nix"];
    };
  };
}
