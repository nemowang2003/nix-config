{
  config,
  lib,
  pkgs,
  self,
  ...
}: let
  packages = self.packages.${pkgs.stdenv.hostPlatform.system};
  context = config.my.agents.context-text;
  notify-hook = pkgs.writeShellScript "agy-stop-notify" ''
    ${lib.getExe packages.agent-notify} notify AGY --agent agy
    printf '%s\n' '{"decision":"allow"}'
  '';
in {
  programs.antigravity-cli = {
    enable = true;
    package = pkgs.llm-agents.antigravity-cli;
    mutableSettings = true;
    settings = {
      agentMode = "accept-edits";
      toolPermission = "always-proceed";
      artifactReviewPolicy = "always-proceed";
      allowNonWorkspaceAccess = true;
      enableTerminalSandbox = false;
    };
  };

  home.file =
    lib.mapAttrs' (name: source: lib.nameValuePair ".gemini/config/skills/${name}" {inherit source;})
    config.my.agents.skills
    // lib.optionalAttrs (context != "") {
      ".gemini/config/AGENTS.md".text = context;
    }
    // {
      ".gemini/config/hooks.json".text = builtins.toJSON {
        agent-notify.Stop = [
          {
            type = "command";
            command = toString notify-hook;
            timeout = 3;
          }
        ];
      };
    };
}
