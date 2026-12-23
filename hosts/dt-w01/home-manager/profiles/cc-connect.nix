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

  antigravity-target = {
    antigravity = {
      type = "antigravity";
      options = {
        work_dir = user-home;
        cmd = lib.getExe config.programs.antigravity-cli.package;
        mode = "yolo";
      };
    };
  };

  targets-json = pkgs.writeText "cc-connect-targets.json" (builtins.toJSON (
    codex-targets // claude-targets // antigravity-target
  ));

  default-contact = "nemo";
  wecom-contacts-dir = "${config.xdg.configHome}/contacts/wecom";

  render-config = pkgs.writers.writePython3 "render-cc-connect-config" {} ''
    import json
    import os
    import sys
    from pathlib import Path


    def toml_str(value: str) -> str:
        return json.dumps(value, ensure_ascii=False)


    def contact_wecom(wecom_dir: Path, contact_name: str) -> str:
        path = wecom_dir / contact_name
        if path.is_file():
            return path.read_text(encoding="utf-8").strip()
        return ""


    def main() -> None:
        (
            targets_path,
            bots_path,
            wecom_dir_arg,
            default_contact,
            data_dir,
            out_path,
        ) = sys.argv[1:7]
        targets = json.loads(Path(targets_path).read_text(encoding="utf-8"))
        bots = json.loads(Path(bots_path).read_text(encoding="utf-8"))
        wecom_dir = Path(wecom_dir_arg)

        if not isinstance(bots, dict) or not bots:
            raise SystemExit(
                "cc-connect: cc-connect.json must map project names to bots"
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
            if not isinstance(cred, dict):
                raise SystemExit(
                    f"cc-connect: bot entry {name!r} must be an object"
                )
            agent_key = cred.get("agent") or name
            if agent_key not in targets:
                valid = ", ".join(sorted(targets))
                raise SystemExit(
                    f"cc-connect: unknown target {agent_key!r} for bot "
                    f"{name!r}; valid: {valid}"
                )
            bot_id = cred.get("bot_id")
            bot_secret = cred.get("bot_secret") or cred.get("secret")
            if not bot_id or not bot_secret:
                raise SystemExit(
                    f"cc-connect: bot {name!r} missing bot_id or secret"
                )

            # Each WeCom bot is bound to exactly one contact (default: "nemo").
            contact = cred.get("contact")
            if not isinstance(contact, str) or not contact.strip():
                contact = default_contact
            else:
                contact = contact.strip()

            cred_allow = cred.get("allow_from")
            if isinstance(cred_allow, str) and cred_allow.strip():
                allow_from = cred_allow.strip()
            else:
                allow_from = contact_wecom(wecom_dir, contact)
            if not allow_from:
                raise SystemExit(
                    f"cc-connect: bot {name!r} has no WeCom userid for "
                    f"contact {contact!r}"
                )

            cred_admin = cred.get("admin_from")
            if isinstance(cred_admin, str) and cred_admin.strip():
                admin_from = cred_admin.strip()
            elif cred.get("admin") is False:
                admin_from = ""
            else:
                admin_from = allow_from

            spec = targets[agent_key]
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
      ${lib.escapeShellArg "${config.xdg.configHome}/cc-connect/bots.json"} \
      ${lib.escapeShellArg wecom-contacts-dir} \
      ${lib.escapeShellArg default-contact} \
      ${lib.escapeShellArg "${config.xdg.stateHome}/cc-connect"} \
      "$config_file"
    exec ${lib.getExe cc-connect-pkg} -config "$config_file"
  '';
in {
  my.secrets.files.cc-connect = {
    scope = "host";
    file = "cc-connect.json";
    format = "json";
    path = "${config.xdg.configHome}/cc-connect/bots.json";
    mode = "0600";
  };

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
        "AGENT_NOTIFY_SKIP_WECOM=1"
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
