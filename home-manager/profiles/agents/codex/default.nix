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
  wecom-relay-enabled = hostname == "dt-w01";
  mk-stop-hooks = codex-home: let
    bot = "codex-${lib.removePrefix ".codex-" (baseNameOf codex-home)}";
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
in {
  programs.codex = {
    enable = true;
    enableMcpIntegration = true;
    # Shared instructions come from `my.agents.context`; Codex-only additions
    # go in `my.codex.contexts`.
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
      # All homes share declarative tools and instructions, but their
      # provider routes, model defaults, credentials, and sessions are independent.
      model_provider = "openai";
    };
    hooks = mk-stop-hooks "${config.home.homeDirectory}/.codex-openai";
  };

  my.codex = {
    package = pkgs.llm-agents.codex;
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
    hooks-for-home = mk-stop-hooks;
  };
}
