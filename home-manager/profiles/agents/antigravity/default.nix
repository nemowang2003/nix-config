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
  crosshome-mcp = pkgs.writeText "agy-crosshome-mcp.json" (builtins.toJSON {
    mcpServers.codex-crosshome-subagent = {
      command = lib.getExe packages.codex-worker-mcp;
      args =
        ["--codex-bin" (lib.getExe config.my.codex.package)]
        ++ lib.concatMap (name: [
          "--backend"
          "${name}=${config.home.homeDirectory}/.codex-${name}"
        ]) ["wcy" "ccswitch"];
      timeoutSeconds = 150;
    };
  });
  plugin-manifest = pkgs.writeText "agy-crosshome-plugin.json" (builtins.toJSON {
    name = "crosshome";
    version = "0.1.0";
    description = "Delegate explicitly requested tasks to other Codex homes.";
  });
  crosshome = pkgs.runCommand "agy-crosshome" {} ''
    mkdir -p "$out/skills/codex-crosshome-subagent"
    cp ${plugin-manifest} "$out/plugin.json"
    cp ${crosshome-mcp} "$out/mcp_config.json"
    cp ${./codex-crosshome-subagent.md} "$out/skills/codex-crosshome-subagent/SKILL.md"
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
      ".gemini/config/plugins/crosshome".source = crosshome;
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
