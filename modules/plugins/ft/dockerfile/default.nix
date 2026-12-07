# containers: dockerfile-language-server + docker-language-server (Dockerfile), the compose
# language service (compose files: ./detect gives them `yaml.docker-compose`), dockerfmt
# (conform) and the treesitter grammar.
{
  flake.wrappers.neovim = {pkgs, ...}: {
    lsp.servers = {
      dockerls.package = pkgs.dockerfile-language-server;
      docker_language_server.package = pkgs.docker-language-server;
      docker_compose_language_service.package = pkgs.docker-compose-language-service;
    };
    format.formatters.dockerfmt = {
      package = pkgs.dockerfmt;
      filetypes = ["dockerfile"];
    };
    treesitter.grammars = ["dockerfile"];
  };
}
