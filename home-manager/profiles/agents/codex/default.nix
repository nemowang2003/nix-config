{
  self,
  config,
  pkgs,
  lib,
  hostname,
  ...
}: let
  # Obsolete agent MCPs were removed. Keep their paths here so activation also
  # cleans mutable live configs from older generations.
  obsolete-agent-mcp-paths = [
    ["mcp_servers" "codex-crosshome-subagent"]
    ["mcp_servers" "codex-worker"]
    ["mcp_servers" "nixd-lsp"]
    ["mcp_servers" "ruff-lsp"]
    ["mcp_servers" "rust-analyzer-lsp"]
    ["mcp_servers" "ty-lsp"]
  ];
  codex-list-sessions = pkgs.writeShellApplication {
    name = "codex-list-sessions";
    runtimeInputs = [pkgs.sqlite];
    text = ''
      if [ "$#" -gt 1 ] || { [ "$#" -eq 1 ] && [ "$1" != --stdout ]; }; then
        echo 'usage: codex-list-sessions [--stdout]' >&2
        exit 2
      fi
      homes=(${lib.escapeShellArgs config.my.codex.home-directories})
      list_sessions() {
        local codex_home database
        for codex_home in "''${homes[@]}"; do
          database="$codex_home/state_5.sqlite"
          if [ -f "$database" ]; then
            printf '%s\n' "$codex_home"
            sqlite3 -readonly -header -column "$database" \
              "SELECT id, cwd, title FROM threads ORDER BY updated_at DESC;"
          fi
        done
      }
      if [ "''${1:-}" = --stdout ]; then
        list_sessions
      else
        read -r -a editor <<< "''${EDITOR:-vi}"
        list_sessions | "''${editor[@]}"
      fi
    '';
  };
  cc-connect-enabled = hostname == "dt-w01";
  mk-stop-hooks = codex-home: let
    project = "codex-${lib.removePrefix ".codex-" (baseNameOf codex-home)}";
  in {
    Stop = [
      {
        matcher = ".*";
        hooks = [
          {
            type = "command";
            command = lib.escapeShellArgs (
              [
                (lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.agent-notify)
                "notify"
                "codex"
                "--url-file"
                "${config.xdg.configHome}/contacts/serverchan/nemo"
              ]
              ++ lib.optionals cc-connect-enabled [
                "--cc-connect-project"
                project
                "--wecom-userid-file"
                "${config.xdg.configHome}/contacts/wecom/nemo"
                "--cc-connect-bin"
                (lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.cc-connect)
                "--switch-hint"
              ]
            );
            timeout = 3;
          }
        ];
      }
    ];
  };
in {
  home.packages = [
    codex-list-sessions
  ];

  my.codex = {
    enable = true;
    enableMcpIntegration = true;
    package = pkgs.llm-agents.codex;
    # Shared instructions come from `my.agents.context`; this option is only for
    # Codex-specific additions.
    skills.astra-orchestrator = ./skills/astra-orchestrator;
    settings = {
      otel.metrics_exporter = "none";
      approval_policy = "never";
      sandbox_mode = "danger-full-access";
      tui.keymap.chat.interrupt_turn = [];
      tui.status_line = [
        "model-with-reasoning"
        "current-dir"
        "git-branch"
        "pull-request-number"
        "branch-changes"
        "run-state"
        "permissions"
        "context-remaining"
        "five-hour-limit"
        "weekly-limit"
      ];
    };

    # All homes share declarative tools and instructions, but their
    # provider routes, model defaults, credentials, and sessions are independent.
    settings.model_provider = "openai";
    homes.wcy = {};
    homes.ccswitch = {
      # CCSwitch owns provider/model selection. Exclude these keys only from
      # the declaration, preserving its live config across activations.
      excluded-settings = [
        ["model_provider"]
        ["model_providers"]
        ["model"]
        ["model_catalog_json"]
      ];
      removed-paths = obsolete-agent-mcp-paths;
    };
    removed-paths =
      obsolete-agent-mcp-paths
      ++ [
        ["model_catalog_json"]
        ["profile"]
      ];

    hooks = mk-stop-hooks "${config.home.homeDirectory}/.codex-openai";
    hooks-for-home = mk-stop-hooks;
  };
}
