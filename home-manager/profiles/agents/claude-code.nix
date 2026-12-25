{
  config,
  lib,
  pkgs,
  self,
  hostname,
  ...
}: let
  native-claude = pkgs.llm-agents.claude-code;
  claude-notify = self.packages.${pkgs.stdenv.hostPlatform.system}.agent-notify;
  wecom-relay-enabled = hostname == "dt-w01";
  mk-stop-hooks = bot: {
    Stop = [
      {
        hooks = [
          {
            type = "command";
            command = lib.escapeShellArgs (
              [
                "${claude-notify}/bin/agent-notify"
                "notify"
                "claude"
                "--agent"
                "claude"
                "--require-transcript"
                "--url-file"
                "${config.xdg.configHome}/contacts/serverchan/nemo"
              ]
              ++ lib.optionals wecom-relay-enabled [
                "--wecom-relay-bot"
                bot
                "--wecom-userid-file"
                "${config.xdg.configHome}/contacts/wecom/nemo"
                "--wecom-relay-bin"
                (lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.agent-wecom-relay)
                "--switch-hint"
              ]
            );
            timeout = 3;
          }
        ];
      }
    ];
  };
  # Like Codex's ~/.codex-openai and ~/.codex-ccswitch, keep the official home
  # separate from ~/.claude and dedicate ~/.claude-ccswitch to cc-switch-cli.
  official-home = "${config.home.homeDirectory}/.claude-anthropic";
  ccswitch-home = "${config.home.homeDirectory}/.claude-ccswitch";
  mk-launcher = command: home: extra-env:
    pkgs.writeShellScriptBin command ''
      export CLAUDE_CONFIG_DIR=${lib.escapeShellArg home}
      ${extra-env}
      exec ${lib.getExe native-claude} "$@"
    '';
  claude-launcher = mk-launcher "claude" official-home "";
  claude-ccswitch-launcher = mk-launcher "claude-ccswitch" ccswitch-home ''
    export CLAUDE_CODE_EFFORT_LEVEL="''${CLAUDE_CODE_EFFORT_LEVEL:-auto}"
    export CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS="''${CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS:-1}"
  '';
  json-format = pkgs.formats.json {};
  theme-slug = "tokyo-catppuccin-${config.catppuccin.flavor}";
  theme-file =
    pkgs.runCommand "claude-code-${theme-slug}.json" {
      nativeBuildInputs = [pkgs.jq];
    } ''
      jq --arg flavor ${lib.escapeShellArg config.catppuccin.flavor} \
        -f ${./claude-code-theme.jq} \
        ${config.catppuccin.sources.palette}/palette.json > "$out"
    '';
  keybindings-file = json-format.generate "claude-code-keybindings.json" {
    "$schema" = "https://www.schemastore.org/claude-code-keybindings.json";
    bindings = [
      {
        context = "Chat";
        bindings = {
          # Prevent accidental single-Esc turn cancellation; Ctrl+C stays hardcoded.
          escape = null;
        };
      }
    ];
  };
  claude-homes = [official-home ccswitch-home];
  ccswitch-static-settings =
    json-format.generate "claude-code-ccswitch-settings.json"
    (lib.recursiveUpdate config.programs.claude-code.settings {
      env = {
        # Third-party Anthropic-compatible gateways (e.g. dacint) reject
        # output_config.effort and experimental beta headers.
        CLAUDE_CODE_EFFORT_LEVEL = "auto";
        CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS = "1";
      };
      hooks = mk-stop-hooks "claude-ccswitch";
    });
in {
  # Consumers (agent-history, agent-wecom-relay, checks) read every config directory that can
  # own a Claude Code session.
  my.claude.home-directories = claude-homes;

  # Shared agent instructions become each config directory's global memory file.
  # The official directory is handled by the upstream option; ccswitch gets the
  # same content because it never reads the official directory.
  programs.claude-code.context = config.my.agents.context-text;
  programs.claude-code.skills = config.my.agents.skills;

  programs.claude-code = {
    enable = true;
    enableMcpIntegration = true;
    package = claude-launcher;
    # Keep the official entry out of the shared ~/.claude, mirroring Codex's
    # ~/.codex-openai. This also makes the upstream module write settings.json
    # and CLAUDE.md here instead of into the default directory.
    configDir = official-home;
    settings = {
      "$schema" = "https://json.schemastore.org/claude-code-settings.json";

      language = "简体中文";
      outputStyle = "default";
      editorMode = "normal";
      theme = "custom:${theme-slug}";
      tui = "fullscreen";
      viewMode = "default";
      syntaxHighlightingDisabled = false;
      diffTool = "terminal";
      externalEditorContext = true;
      respectGitignore = true;
      emojiCompletionEnabled = false;
      autoScrollEnabled = true;
      wheelScrollAccelerationEnabled = false;
      spinnerTipsEnabled = false;
      showTurnDuration = true;
      terminalProgressBarEnabled = true;
      preferredNotifChannel = "terminal_bell";
      awaySummaryEnabled = true;

      cleanupPeriodDays = 180;
      autoMemoryEnabled = true;
      autoCompactEnabled = true;
      fileCheckpointingEnabled = true;
      showClearContextOnPlanAccept = true;
      respondToBashCommands = false;
      autoConnectIde = true;
      autoInstallIdeExtension = false;
      feedbackSurveyRate = 0;
      fastMode = false;
      fastModePerSessionOptIn = true;

      # Match the existing Codex autonomy and repository commit workflow.
      permissions.defaultMode = "bypassPermissions";
      # The CLI normally saves this after confirmation; our settings are read-only.
      skipDangerousModePermissionPrompt = true;
      includeGitInstructions = false;
      attribution = {
        commit = "";
        pr = "";
        sessionUrl = false;
      };
      worktree = {
        baseRef = "head";
        # Automatic bg+attach should keep ordinary terminal sessions in cwd.
        # Explicit --worktree still requests an isolated worktree.
        bgIsolation = "none";
      };
      env.DISABLE_UPDATES = "1";
      statusLine = {
        type = "command";
        command = lib.getExe pkgs.llm-agents.ccstatusline;
        padding = 0;
      };
      hooks = mk-stop-hooks "claude-anthropic";
    };
  };

  home.file =
    lib.mapAttrs' (name: source:
      lib.nameValuePair "${ccswitch-home}/skills/${name}" {inherit source;})
    config.my.agents.skills
    // lib.genAttrs (map (home: "${home}/themes/${theme-slug}.json") claude-homes) (_: {
      source = theme-file;
    })
    // lib.genAttrs (map (home: "${home}/keybindings.json") claude-homes) (_: {
      source = keybindings-file;
    })
    // lib.optionalAttrs (config.my.agents.context-text != "") {
      "${ccswitch-home}/CLAUDE.md".text = config.my.agents.context-text;
    };

  # Keep ~/.claude-ccswitch/settings.json mutable so `cc-switch --app claude`
  # owns provider URLs, tokens, and model env vars while activation keeps
  # shared UI, permissions, statusLine, and Stop hook settings in sync.
  home.activation.mutable-claude-ccswitch-settings = lib.hm.dag.entryAfter ["linkGeneration"] (
    lib.hm.generators.mkImpureConfigMerger {
      inherit pkgs;
      path = "${ccswitch-home}/settings.json";
      format = "json";
      empty = "{}";
      mode = "600";
      staticSettings = ccswitch-static-settings;
      jqOperation = "$dynamic * $static";
    }
  );

  home.packages = [
    pkgs.llm-agents.ccstatusline
    claude-ccswitch-launcher
  ];
}
