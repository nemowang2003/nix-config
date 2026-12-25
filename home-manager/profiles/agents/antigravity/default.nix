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
  flavor-names = {
    latte = "Latte";
    frappe = "Frappé";
    macchiato = "Macchiato";
    mocha = "Mocha";
  };
  theme-slug = "tokyo-catppuccin-${config.catppuccin.flavor}";
  theme-name = "Tokyo Catppuccin ${flavor-names.${config.catppuccin.flavor} or config.catppuccin.flavor}";
  theme-file =
    pkgs.runCommand "antigravity-${theme-slug}.json" {
      nativeBuildInputs = [pkgs.jq];
    } ''
      jq --arg flavor ${lib.escapeShellArg config.catppuccin.flavor} \
        -f ${./theme.jq} \
        ${config.catppuccin.sources.palette}/palette.json > "$out"
    '';
  statusline-palette =
    pkgs.runCommand "agy-statusline-palette-${config.catppuccin.flavor}.json" {
      nativeBuildInputs = [pkgs.jq];
    } ''
      jq --arg flavor ${lib.escapeShellArg config.catppuccin.flavor} \
        '.[$flavor].colors | map_values(.rgb)' \
        ${config.catppuccin.sources.palette}/palette.json > "$out"
    '';
  statusline-command = pkgs.writeShellScript "agy-statusline" ''
    export PATH="${lib.makeBinPath [pkgs.git pkgs.gh]}:$PATH"
    export AGY_STATUSLINE_PALETTE=${lib.escapeShellArg (toString statusline-palette)}
    exec ${lib.getExe pkgs.python3} ${./statusline.py}
  '';
  # Prevent agy's macOS Option-as-Alt heuristic from treating Chinese IME quotes (“ / ‘) as Alt+[ / Alt+].
  agy-package = pkgs.symlinkJoin {
    name = "antigravity-cli-wrapped-${lib.getVersion pkgs.llm-agents.antigravity-cli}";
    paths = [pkgs.llm-agents.antigravity-cli];
    nativeBuildInputs = [pkgs.makeWrapper];
    meta = pkgs.llm-agents.antigravity-cli.meta // {mainProgram = "agy";};
    postBuild = ''
      wrapProgram "$out/bin/agy" \
        --set-default AGY_CLI_MAC_OPTION_AS_ALT 0
    '';
  };
in {
  programs.antigravity-cli = {
    enable = true;
    package = agy-package;
    mutableSettings = true;
    settings = {
      agentMode = "accept-edits";
      toolPermission = "always-proceed";
      artifactReviewPolicy = "always-proceed";
      allowNonWorkspaceAccess = true;
      enableTerminalSandbox = false;
      sharedServer = "auto-start";
      colorScheme = theme-name;
      statusLine = {
        type = "command";
        command = toString statusline-command;
        enabled = true;
        padding = 0;
      };
    };
  };

  home.file =
    lib.mapAttrs' (name: source: lib.nameValuePair ".gemini/config/skills/${name}" {inherit source;})
    config.my.agents.skills
    // lib.optionalAttrs (context != "") {
      ".gemini/config/AGENTS.md".text = context;
    }
    // {
      ".gemini/antigravity-cli/themes/${theme-slug}.json".source = theme-file;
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
