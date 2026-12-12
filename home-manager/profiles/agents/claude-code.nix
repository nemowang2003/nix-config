{
  config,
  cfg,
  lib,
  pkgs,
  self,
  ...
}: let
  providers = {
    tca = {
      base-url = "http://10.198.20.38:3821";
      model = "deepseek-v4-flash-local";
    };
    dacint = {
      base-url = "https://dacintapi.de5.net";
      model = "DeepSeek-V4.1-Flash-1017";
    };
  };
  native-claude = pkgs.llm-agents.claude-code;
  claude-tools = self.packages.${pkgs.stdenv.hostPlatform.system}.claude-code-tools;
  claude-notify = self.packages.${pkgs.stdenv.hostPlatform.system}.agent-notify;
  # Like Codex's ~/.codex-openai, the official entry gets an explicit home
  # instead of the shared ~/.claude default. Naming it here keeps the launcher,
  # the upstream module and the published home list on one value.
  official-home = "${config.home.homeDirectory}/.claude-anthropic";
  mk-launcher = command: home: key:
    pkgs.writeShellScriptBin command ''
      ${lib.optionalString (key != null) ''
        case "''${1:-}" in
          daemon|auth|--help|-h|--version|-v) ;;
          *)
            if [ ! -r ${lib.escapeShellArg key} ]; then
              echo ${lib.escapeShellArg "${command}: missing API key (requires trusted host secrets)"} >&2
              exit 1
            fi
            ;;
        esac
      ''}
      exec ${claude-tools}/bin/claude-daemon \
        --config-dir ${lib.escapeShellArg home} \
        --claude-bin ${lib.getExe native-claude} \
        --version ${lib.escapeShellArg native-claude.version} launch -- "$@"
    '';
  claude-launcher = mk-launcher "claude" official-home null;
  provider-home = name: "${config.home.homeDirectory}/.claude-${name}";
  secret-path = name: "${config.xdg.configHome}/claude-code/${name}-api-key";
  json-format = pkgs.formats.json {};
  theme-slug = "catppuccin-${config.catppuccin.flavor}";
  theme-file =
    pkgs.runCommand "claude-code-${theme-slug}.json" {
      nativeBuildInputs = [pkgs.jq];
    } ''
      jq --arg flavor ${lib.escapeShellArg config.catppuccin.flavor} \
        -f ${./claude-code-theme.jq} \
        ${config.catppuccin.sources.palette}/palette.json > "$out"
    '';
  claude-homes = [official-home] ++ map provider-home (lib.attrNames providers);
  provider-settings = name: provider:
    lib.recursiveUpdate config.programs.claude-code.settings {
      inherit (provider) model;
      apiKeyHelper = lib.escapeShellArgs [(lib.getExe' pkgs.coreutils "cat") (secret-path name)];
      env = {
        ANTHROPIC_BASE_URL = provider.base-url;
        ANTHROPIC_API_KEY = "";
        ANTHROPIC_AUTH_TOKEN = "";
        CLAUDE_CODE_OAUTH_TOKEN = "";
        CLAUDE_CODE_USE_BEDROCK = "0";
        CLAUDE_CODE_USE_VERTEX = "0";
        CLAUDE_CODE_USE_FOUNDRY = "0";
        ANTHROPIC_DEFAULT_OPUS_MODEL = provider.model;
        ANTHROPIC_DEFAULT_SONNET_MODEL = provider.model;
        ANTHROPIC_DEFAULT_HAIKU_MODEL = provider.model;
        # These gateways do not implement Claude's effort/context extensions.
        CLAUDE_CODE_EFFORT_LEVEL = "auto";
        CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS = "1";
      };
    };
in {
  # The relay and agent-notify need every config directory that can own a
  # session, so publish the same list they use for themes.
  my.claude.home-directories = claude-homes;

  # Shared agent instructions become each config directory's global memory file.
  # The official directory is handled by the upstream option; provider homes get
  # the same content because they never read the official directory.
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
        command = "${claude-tools}/bin/claude-statusline";
        padding = 1;
        refreshInterval = 5;
      };
      hooks.Stop = [
        {
          hooks = [
            {
              type = "command";
              command = lib.escapeShellArgs (
                ["${claude-notify}/bin/agent-notify" "notify" "claude" "--agent" "claude" "--title" "Claude完成" "--require-transcript"]
                ++ lib.optional cfg.notify-wecom "--wecom-relay"
              );
              timeout = 3;
            }
          ];
        }
      ];
    };
  };

  # Only credentials are secret. Settings contain a helper command that reads
  # the materialized key at runtime, including in background workers.
  my.secrets.files = lib.mapAttrs' (name: _:
    lib.nameValuePair "claude-code-${name}-api-key" {
      scope = "trusted";
      file = "claude-code-${name}.json";
      format = "json";
      key = "api-key";
      path = secret-path name;
      mode = "0600";
      enable = cfg.trusted;
    })
  providers;

  home.file =
    lib.mapAttrs' (name: provider:
      lib.nameValuePair "${provider-home name}/settings.json" {
        source = json-format.generate "claude-code-${name}-settings.json" (provider-settings name provider);
      })
    providers
    // lib.concatMapAttrs (provider-name: _:
      lib.mapAttrs' (name: source:
        lib.nameValuePair "${provider-home provider-name}/skills/${name}" {inherit source;})
      config.my.agents.skills)
    providers
    // lib.genAttrs (map (home: "${home}/themes/${theme-slug}.json") claude-homes) (_: {
      source = theme-file;
    })
    // lib.optionalAttrs (config.my.agents.context-text != "") (
      # The official config directory is written by programs.claude-code.context;
      # defining it here too would concatenate the same text twice, because
      # `text` merges as lines. Provider homes never read the official
      # directory, so they need their own copy.
      lib.genAttrs (map (home: "${home}/CLAUDE.md") (map provider-home (lib.attrNames providers))) (_: {
        text = config.my.agents.context-text;
      })
    );

  xdg.configFile."claude-code/homes.json".source = json-format.generate "claude-homes.json" (
    [
      {
        name = "anthropic";
        home = official-home;
        command = "${config.home.profileDirectory}/bin/claude";
      }
    ]
    ++ lib.mapAttrsToList (name: _: {
      inherit name;
      home = provider-home name;
      command = "${config.home.profileDirectory}/bin/claude-${name}";
    })
    providers
  );

  home.packages =
    [claude-tools]
    ++ lib.mapAttrsToList (name: _: mk-launcher "claude-${name}" (provider-home name) (secret-path name))
    providers;
}
