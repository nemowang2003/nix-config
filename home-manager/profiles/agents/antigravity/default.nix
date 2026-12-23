{
  config,
  lib,
  pkgs,
  self,
  hostname,
  ...
}: let
  packages = self.packages.${pkgs.stdenv.hostPlatform.system};
  context = config.my.agents.context-text;
  wecom-relay-enabled = hostname == "dt-w01";
  notify-args =
    [
      (lib.getExe packages.agent-notify)
      "notify"
      "antigravity"
      "--agent"
      "agy"
      "--url-file"
      "${config.xdg.configHome}/contacts/serverchan/nemo"
    ]
    ++ lib.optionals wecom-relay-enabled [
      "--wecom-relay-bot"
      "antigravity"
      "--wecom-userid-file"
      "${config.xdg.configHome}/contacts/wecom/nemo"
      "--wecom-relay-bin"
      (lib.getExe packages.agent-wecom-relay)
      "--switch-hint"
    ];
  notify-hook = pkgs.writeShellScript "agy-stop-notify" ''
    ${lib.escapeShellArgs notify-args}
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
