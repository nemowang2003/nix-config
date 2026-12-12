{
  config,
  lib,
  ...
}: let
  cfg = config.my.agents;

  render-context-chunk = chunk:
    if builtins.isPath chunk
    then builtins.readFile chunk
    else chunk;

  context-chunks =
    lib.filter
    (chunk: chunk != "")
    (map (chunk: lib.trim (render-context-chunk chunk)) cfg.context);
in {
  options.my.agents = {
    skills = lib.mkOption {
      type = lib.types.attrsOf lib.types.path;
      default = {};
      description = ''
        Agent-neutral skills indexed by name. Each value is a directory with
        a SKILL.md entrypoint and any references, assets or agent metadata.
        Agent integrations install each directory into their own skill search
        path, including isolated homes. Keep agent-specific skills in that
        agent's own skills option, using an attribute set to allow merging.
      '';
      example = lib.literalExpression ''
        {
          diagnosing-bugs = ./skills/diagnosing-bugs;
        }
      '';
    };

    context = lib.mkOption {
      type = lib.types.listOf (lib.types.either lib.types.lines lib.types.path);
      default = [];
      description = ''
        Agent-neutral global instructions, in priority order. Each element is
        either inline content or a path to a file.

        Agent modules render the assembled
        {option}`my.agents.context-text` into their own global instructions
        file: Codex writes {file}`AGENTS.md` in every {env}`CODEX_HOME`, Claude
        Code writes {file}`CLAUDE.md` in every config directory. A new agent
        integration must do the equivalent before it is considered wired up;
        keep agent-specific additions in that agent's own option instead of
        here.

        Host modules can combine {command}`lib.mkBefore`, {command}`lib.mkAfter`
        and {command}`lib.mkForce` with {command}`lib.mkMerge` to add
        host-specific sections around the shared content.
      '';
      example = lib.literalExpression ''
        # hosts/<hostname>/home-manager/profiles/agents.nix
        {
          my.agents.context = lib.mkAfter [
            '''
              ## Host-specific instructions
            '''
          ];
        }
      '';
    };

    context-text = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      description = "Assembled non-empty context chunks joined by blank lines, with a trailing newline when non-empty so it can be written to a file as is. Agent modules consume this instead of re-rendering {option}`my.agents.context` themselves.";
    };
  };

  config = {
    assertions =
      lib.mapAttrsToList (name: source: {
        assertion = builtins.match "[a-z0-9][a-z0-9-]*" name != null && lib.pathIsDirectory source && builtins.pathExists (source + "/SKILL.md");
        message = "my.agents.skills.${name} must have a lowercase kebab-case name and point to a directory containing SKILL.md.";
      })
      cfg.skills;

    my.agents.context-text =
      if context-chunks == []
      then ""
      else lib.concatStringsSep "\n\n" context-chunks + "\n";
  };
}
