{lib, ...}: {
  # Shared instructions for every coding agent on every host. Agent modules
  # (Codex, Claude Code) render `my.agents.context-text` into their own global
  # instructions file; see modules/agents.nix.
  my.agents.context = [./AGENTS.md];
  my.agents.skills = lib.mapAttrs (name: _: ./skills + "/${name}") (
    lib.filterAttrs (_: type: type == "directory") (builtins.readDir ./skills)
  );
}
