{
  config,
  lib,
  pkgs,
  ...
}: let
  codex-ccswitch-home = "${config.home.homeDirectory}/.codex-ccswitch";
  claude-ccswitch-home = "${config.home.homeDirectory}/.claude-ccswitch";
  cc-switch = pkgs.symlinkJoin {
    name = "cc-switch-cli-${lib.getVersion pkgs.llm-agents.cc-switch-cli}";
    paths = [pkgs.llm-agents.cc-switch-cli];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram "$out/bin/cc-switch" \
        --set CODEX_HOME ${lib.escapeShellArg codex-ccswitch-home} \
        --set CLAUDE_CONFIG_DIR ${lib.escapeShellArg claude-ccswitch-home}
    '';
  };
in {
  # Shared instructions for every coding agent on every host. Agent modules
  # (Codex, Claude Code, Antigravity) render `my.agents.context-text` into
  # their own global instructions file; see modules/agents.nix.
  my.agents.context = [./AGENTS.md];
  my.agents.skills = lib.mapAttrs (name: _: ./skills + "/${name}") (
    lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./skills)
  );

  home.packages = [cc-switch];
}
