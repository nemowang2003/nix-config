{
  self,
  config,
  pkgs,
  lib,
  cfg,
  ...
}: let
  ccswitch-home = "${config.home.homeDirectory}/.codex-ccswitch";

  # Agent-side LSP MCPs were removed. Keep their paths here so activation also
  # cleans mutable live configs from older generations.
  obsolete-agent-mcp-paths = [
    ["mcp_servers" "codex-worker"]
    ["mcp_servers" "nixd-lsp"]
    ["mcp_servers" "ruff-lsp"]
    ["mcp_servers" "rust-analyzer-lsp"]
    ["mcp_servers" "ty-lsp"]
  ];
  cc-switch = pkgs.symlinkJoin {
    name = "cc-switch-cli-${lib.getVersion pkgs.llm-agents.cc-switch-cli}";
    paths = [pkgs.llm-agents.cc-switch-cli];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram "$out/bin/cc-switch" --set CODEX_HOME ${lib.escapeShellArg ccswitch-home}
    '';
  };
  codex-list-sessions = pkgs.writeShellApplication {
    name = "codex-list-sessions";
    runtimeInputs = [pkgs.jq pkgs.sqlite];
    text = ''
      if [ "$#" -gt 1 ] || { [ "$#" -eq 1 ] && [ "$1" != --stdout ]; }; then
        echo 'usage: codex-list-sessions [--stdout]' >&2
        exit 2
      fi
      registry="''${XDG_CONFIG_HOME:-${config.xdg.configHome}}/agent-notify/homes.json"
      homes_text=$(jq -er 'if type == "array" and length > 0 and all(.[]; type == "string" and startswith("/")) then .[] else error("invalid Codex home registry") end' "$registry")
      mapfile -t homes <<< "$homes_text"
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
  mk-hooks = codex-home: {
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
                "--title"
                "CLI完成"
                "--codex-home"
                codex-home
              ]
              ++ lib.optional cfg.notify-wecom "--wecom-relay"
            );
            timeout = 3;
          }
        ];
      }
    ];
  };
in {
  # Read on each invocation, so existing shells need not refresh sessionVariables.
  xdg.configFile."agent-notify/homes.json".text = builtins.toJSON config.my.codex.home-directories;

  home.packages = [
    codex-list-sessions
    cc-switch
    self.packages.${pkgs.stdenv.hostPlatform.system}.codex-worker-mcp
  ];

  my.codex = {
    enable = true;
    enableMcpIntegration = true;
    package = pkgs.llm-agents.codex;
    # Shared instructions come from `my.agents.context`; this option is only for
    # Codex-specific additions.
    skills.astra-orchestrator = ./skills/astra-orchestrator;
    skills.codex-crosshome-subagent = ./skills/codex-crosshome-subagent;
    contexts = [
      ''
        Use $codex-crosshome-subagent only when the user explicitly requests
        delegation across CODEX_HOME directories. Use native sub-agent tools
        for ordinary delegation.
      ''
    ];
    settings = {
      mcp_servers.codex-crosshome-subagent = {
        enabled = true;
        tool_timeout_sec = 150;
        # Keep tools deferred: CodeModeOnly would inline their full declarations.
        # The explicit skill discovers the tools when needed.
        omit_tools_from = ["direct"];
        command = lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.codex-worker-mcp;
        args =
          ["--codex-bin" (lib.getExe config.my.codex.package)]
          ++ lib.concatMap (home: ["--backend" "${lib.removePrefix ".codex-" (baseNameOf home)}=${home}"])
          config.my.codex.home-directories;
      };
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

    # agent-notify wiring. Turn completion is driven by the Stop hook (the
    # legacy `notify` config key is slated for removal); agent-notify always
    # exits 0 so it never blocks a turn. No SessionEnd hook: it fires on every
    # teardown with a constant reason; stale route state can be removed with
    # `agent-notify cleanup`, using Codex's thread database as source of truth.
    hooks = mk-hooks "${config.home.homeDirectory}/.codex-openai";
    hooks-for-home = mk-hooks;
  };
}
