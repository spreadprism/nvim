# agents: pi skills that explain parts of this config to the agent working in a project with
# it (e.g. "setup workspace" -> how to write that project's `.nvim.lua`). No init.lua.
# A module declares its skill, the directory is built here:
#   agents.skills.<name>.source = ./SKILL.md;                 # frontmatter `name: <name>`
#   agents.skills.<name>.files."types/foo.lua" = ./_meta.lua; # next to it, linked from SKILL.md
# Other modules may add files to a skill they don't own (database adds its `db` types to the
# workspace one). The result, `agents.out.<name>` (a directory holding SKILL.md), is what the
# pi wrapper takes (`skills = neovim.configuration.agents.out;`, workbench's
# modules/pi/agent-dir.nix). Live state (workspace state, running servers, dap sessions) is not
# baked in: the skill points the agent at the `nvim_*` tools of the context socket.
{
  flake.wrappers.neovim = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (lib) types mkOption;
  in {
    options.agents = {
      skills = mkOption {
        default = {};
        description = "pi skills about this config, by skill name (= the frontmatter `name`).";
        type = types.attrsOf (types.submodule {
          options = {
            source = mkOption {
              type = types.path;
              description = "The SKILL.md: frontmatter (`name`, `description`), then the body.";
            };
            files = mkOption {
              type = types.attrsOf types.path;
              default = {};
              description = "Files next to SKILL.md, by relative path (referenced from its body).";
            };
          };
        });
      };
      out = mkOption {
        type = types.attrsOf types.package;
        readOnly = true;
        description = "One directory per skill (SKILL.md + its files), for pi's `skills` option.";
      };
    };

    config.agents.out =
      lib.mapAttrs (name: skill:
        pkgs.runCommand "pi-skill-${name}" {} ''
          install -Dm444 ${skill.source} $out/SKILL.md
          ${lib.concatStrings (lib.mapAttrsToList (rel: src: ''
              install -Dm444 ${src} $out/${lib.escapeShellArg rel}
            '')
            skill.files)}
        '')
      config.agents.skills;
  };
}
