{
  config,
  lib,
  pkgs,
  self,
  ...
}: let
  user-home = config.home.homeDirectory;
  cc-connect-pkg = self.packages.${pkgs.stdenv.hostPlatform.system}.cc-connect;
  windows-path = lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.wsl-windows-path;

  codex-targets = builtins.listToAttrs (map (home: let
    name = "codex-${lib.removePrefix ".codex-" (baseNameOf home)}";
  in
    lib.nameValuePair name {
      type = "codex";
      options = {
        work_dir = user-home;
        cmd = lib.getExe config.my.codex.package;
        codex_home = home;
        backend = "app_server";
        mode = "yolo";
      };
    })
  config.my.codex.home-directories);

  claude-targets = builtins.listToAttrs (map (home: let
    suffix = lib.removePrefix ".claude-" (baseNameOf home);
    name = "claude-${suffix}";
  in
    lib.nameValuePair name {
      type = "claudecode";
      options = {
        work_dir = user-home;
        cmd = lib.getExe pkgs.llm-agents.claude-code;
        mode = "bypassPermissions";
        env =
          {
            CLAUDE_CONFIG_DIR = home;
          }
          // lib.optionalAttrs (suffix == "ccswitch") {
            CLAUDE_CODE_EFFORT_LEVEL = "auto";
            CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS = "1";
          };
      };
    })
  config.my.claude.home-directories);

  agy-target = {
    agy = {
      type = "antigravity";
      options = {
        work_dir = user-home;
        cmd = lib.getExe config.programs.antigravity-cli.package;
        mode = "yolo";
      };
    };
  };

  targets-json = pkgs.writeText "cc-connect-targets.json" (builtins.toJSON (
    codex-targets // claude-targets // agy-target
  ));

  render-config = pkgs.writers.writePython3 "render-cc-connect-config" {} ''
    import json
    import os
    import sys
    from pathlib import Path


    def toml_str(value: str) -> str:
        return json.dumps(value, ensure_ascii=False)


    def main() -> None:
        targets_path, wecom_path, routes_path, data_dir, out_path = sys.argv[1:6]
        targets = json.loads(Path(targets_path).read_text(encoding="utf-8"))
        wecom = json.loads(Path(wecom_path).read_text(encoding="utf-8"))

        default_allow = ""
        default_admin = ""
        routes = {}
        if Path(routes_path).is_file():
            loaded = json.loads(Path(routes_path).read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                routes = loaded

        top_allow = wecom.get("allow_from")
        if isinstance(top_allow, str) and top_allow.strip():
            default_allow = top_allow.strip()
        elif routes:
            ids = []
            for entry in routes.values():
                if isinstance(entry, dict):
                    uid = entry.get("wecom")
                    if isinstance(uid, str):
                        uid = uid.strip()
                        if uid and uid not in ids:
                            ids.append(uid)
            if ids:
                default_allow = ",".join(ids)
        if not default_allow:
            default_allow = "*"

        top_admin = wecom.get("admin_from")
        if isinstance(top_admin, str) and top_admin.strip():
            default_admin = top_admin.strip()
        elif isinstance(routes.get("me"), dict):
            me_uid = routes["me"].get("wecom")
            if isinstance(me_uid, str) and me_uid.strip():
                default_admin = me_uid.strip()

        raw_bots = wecom.get("bots")
        has_top_bot = wecom.get("bot_id") and (
            wecom.get("secret") or wecom.get("bot_secret")
        )
        if isinstance(raw_bots, dict) and raw_bots:
            bots = raw_bots
        elif has_top_bot:
            default_project = wecom.get("default_project") or "codex-openai"
            bots = {default_project: wecom}
        else:
            raise SystemExit(
                "cc-connect: wecom.json requires bot_id/secret or 'bots'"
            )

        lines = [
            f"language = {toml_str('zh')}",
            f"data_dir = {toml_str(data_dir)}",
            "",
            "[log]",
            'level = "info"',
            "",
        ]

        for name, cred in bots.items():
            if name not in targets:
                valid = ", ".join(sorted(targets))
                raise SystemExit(
                    f"cc-connect: unknown project {name!r}; valid: {valid}"
                )
            if not isinstance(cred, dict):
                raise SystemExit(
                    f"cc-connect: bot entry {name!r} must be an object"
                )
            bot_id = cred.get("bot_id")
            bot_secret = cred.get("bot_secret") or cred.get("secret")
            if not bot_id or not bot_secret:
                raise SystemExit(
                    f"cc-connect: bot {name!r} missing bot_id or secret"
                )
            cred_allow = cred.get("allow_from")
            allow_from = (
                cred_allow.strip()
                if isinstance(cred_allow, str) and cred_allow.strip()
                else default_allow
            )
            cred_admin = cred.get("admin_from")
            admin_from = (
                cred_admin.strip()
                if isinstance(cred_admin, str) and cred_admin.strip()
                else default_admin
            )
            spec = targets[name]
            opts = dict(spec["options"])
            work_dir = cred.get("work_dir")
            if isinstance(work_dir, str) and work_dir.strip():
                opts["work_dir"] = work_dir.strip()
            env_map = opts.pop("env", None)

            lines.append("[[projects]]")
            lines.append(f"name = {toml_str(name)}")
            lines.append("reset_on_idle_mins = 0")
            lines.append("agent_session_idle_timeout_mins = 5")
            if admin_from:
                lines.append(f"admin_from = {toml_str(admin_from)}")
            lines.append("")
            lines.append("[projects.agent]")
            lines.append(f"type = {toml_str(spec['type'])}")
            lines.append("")
            lines.append("[projects.agent.options]")
            for k, v in opts.items():
                lines.append(f"{k} = {toml_str(v)}")
            if isinstance(env_map, dict) and env_map:
                lines.append("")
                lines.append("[projects.agent.options.env]")
                for k, v in env_map.items():
                    lines.append(f"{k} = {toml_str(v)}")
            lines.append("")
            lines.append("[[projects.platforms]]")
            lines.append('type = "wecom"')
            lines.append("")
            lines.append("[projects.platforms.options]")
            lines.append('mode = "websocket"')
            lines.append(f"bot_id = {toml_str(bot_id)}")
            lines.append(f"bot_secret = {toml_str(bot_secret)}")
            lines.append(f"allow_from = {toml_str(allow_from)}")
            ws_url = cred.get("ws_url")
            if isinstance(ws_url, str) and ws_url.strip():
                lines.append(f"ws_url = {toml_str(ws_url.strip())}")
            lines.append("")

        out = Path(out_path)
        out.parent.mkdir(parents=True, exist_ok=True)
        fd = os.open(out, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write("\n".join(lines))


    if __name__ == "__main__":
        main()
  '';

  launcher = pkgs.writeShellScript "cc-connect-launcher" ''
    set -euo pipefail
    export PATH="${config.home.profileDirectory}/bin:/run/current-system/sw/bin:$PATH$(${windows-path})"
    runtime_dir="''${XDG_RUNTIME_DIR:-/tmp}/cc-connect"
    config_file="$runtime_dir/config.toml"
    ${render-config} \
      ${targets-json} \
      ${lib.escapeShellArg "${config.xdg.configHome}/cc-connect/wecom.json"} \
      ${lib.escapeShellArg "${config.xdg.configHome}/agent-notify/routes.json"} \
      ${lib.escapeShellArg "${config.xdg.stateHome}/cc-connect"} \
      "$config_file"
    exec ${lib.getExe cc-connect-pkg} -config "$config_file"
  '';
in {
  home.packages = [cc-connect-pkg];

  systemd.user.services.cc-connect = {
    Unit = {
      Description = "cc-connect: 企业微信智能机器人与本地编码代理桥接";
      Requires = ["sops-nix.service"];
      After = ["sops-nix.service"];
    };
    Service = {
      Type = "simple";
      WorkingDirectory = user-home;
      EnvironmentFile =
        lib.optional (builtins.pathExists self.sops.env.common-file)
        "${config.xdg.configHome}/sops-nix/env/common";
      Environment = [
        "XDG_CACHE_HOME=${config.xdg.cacheHome}"
        "XDG_CONFIG_HOME=${config.xdg.configHome}"
        "XDG_STATE_HOME=${config.xdg.stateHome}"
      ];
      ExecStart = "${launcher}";
      Restart = "on-failure";
      RestartSec = "5s";
      KillSignal = "SIGINT";
      TimeoutStopSec = "15s";
    };
    Install.WantedBy = ["default.target"];
  };
}
