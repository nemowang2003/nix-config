{
  config,
  lib,
  pkgs,
  self,
  ...
}: let
  user-home = config.home.homeDirectory;
  relay-pkg = self.packages.${pkgs.stdenv.hostPlatform.system}.agent-wecom-relay;
  windows-path = lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.wsl-windows-path;

  codex-targets = builtins.listToAttrs (map (home: let
    name = "codex-${lib.removePrefix ".codex-" (baseNameOf home)}";
  in
    lib.nameValuePair name {
      agent = "codex";
      cmd = lib.getExe config.my.codex.package;
      inherit home;
      work_dir = user-home;
    })
  config.my.codex.home-directories);

  claude-targets = builtins.listToAttrs (map (home: let
    suffix = lib.removePrefix ".claude-" (baseNameOf home);
    name = "claude-${suffix}";
  in
    lib.nameValuePair name ({
        agent = "claude";
        cmd = lib.getExe pkgs.llm-agents.claude-code;
        inherit home;
        work_dir = user-home;
      }
      // lib.optionalAttrs (suffix == "ccswitch") {
        env = {
          CLAUDE_CODE_EFFORT_LEVEL = "auto";
          CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS = "1";
        };
      }))
  config.my.claude.home-directories);

  antigravity-target = {
    antigravity = {
      agent = "antigravity";
      cmd = lib.getExe config.programs.antigravity-cli.package;
      work_dir = user-home;
    };
  };

  targets-json = pkgs.writeText "agent-wecom-relay-targets.json" (builtins.toJSON (
    codex-targets // claude-targets // antigravity-target
  ));

  default-contact = "nemo";
  wecom-contacts-dir = "${config.xdg.configHome}/contacts/wecom";

  render-config = pkgs.writers.writePython3 "render-wecom-relay-config" {} ''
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
            state_dir,
            default_work_dir,
            out_path,
        ) = sys.argv[1:8]
        targets = json.loads(Path(targets_path).read_text(encoding="utf-8"))
        bots = json.loads(Path(bots_path).read_text(encoding="utf-8"))
        wecom_dir = Path(wecom_dir_arg)

        if not isinstance(bots, dict) or not bots:
            raise SystemExit(
                "agent-wecom-relay: bots.json must map bot names to credentials"
            )

        socket_path = str(Path(state_dir) / "relay.sock")
        lines = [
            f"state_dir = {toml_str(state_dir)}",
            f"socket_path = {toml_str(socket_path)}",
            f"default_work_dir = {toml_str(default_work_dir)}",
            'log_level = "info"',
            "",
        ]

        for name, cred in bots.items():
            if not isinstance(cred, dict):
                raise SystemExit(
                    f"agent-wecom-relay: bot entry {name!r} must be an object"
                )
            target_key = cred.get("agent") or name
            if target_key not in targets:
                valid = ", ".join(sorted(targets))
                raise SystemExit(
                    f"agent-wecom-relay: unknown target {target_key!r} for bot "
                    f"{name!r}; valid: {valid}"
                )
            bot_id = cred.get("bot_id")
            bot_secret = cred.get("bot_secret") or cred.get("secret")
            if not bot_id or not bot_secret:
                raise SystemExit(
                    f"agent-wecom-relay: bot {name!r} missing bot_id or secret"
                )

            contact = cred.get("contact")
            if not isinstance(contact, str) or not contact.strip():
                contact = default_contact
            else:
                contact = contact.strip()

            cred_allow = cred.get("allow_from")
            if isinstance(cred_allow, list):
                allow_list = [
                    item.strip()
                    for item in cred_allow
                    if isinstance(item, str) and item.strip()
                ]
            elif isinstance(cred_allow, str) and cred_allow.strip():
                allow_list = [
                    item.strip()
                    for item in cred_allow.split(",")
                    if item.strip()
                ]
            else:
                userid = contact_wecom(wecom_dir, contact)
                allow_list = [userid] if userid else []

            if not allow_list:
                raise SystemExit(
                    f"agent-wecom-relay: bot {name!r} has no WeCom userid for "
                    f"contact {contact!r}"
                )

            spec = targets[target_key]
            work_dir = cred.get("work_dir")
            if not isinstance(work_dir, str) or not work_dir.strip():
                work_dir = spec.get("work_dir") or default_work_dir
            else:
                work_dir = work_dir.strip()

            lines.append(f"[bots.{toml_str(name)}]")
            lines.append(f"agent = {toml_str(spec['agent'])}")
            lines.append(f"cmd = {toml_str(spec['cmd'])}")
            if spec.get("home"):
                lines.append(f"home = {toml_str(spec['home'])}")
            lines.append(f"work_dir = {toml_str(work_dir)}")
            lines.append(f"bot_id = {toml_str(bot_id)}")
            lines.append(f"bot_secret = {toml_str(bot_secret)}")
            allow_toml = ", ".join(toml_str(u) for u in allow_list)
            lines.append(f"allow_from = [{allow_toml}]")
            ws_url = cred.get("ws_url")
            if isinstance(ws_url, str) and ws_url.strip():
                lines.append(f"ws_url = {toml_str(ws_url.strip())}")

            env_map = spec.get("env")
            if isinstance(env_map, dict) and env_map:
                lines.append("")
                lines.append(f"[bots.{toml_str(name)}.env]")
                for k, v in env_map.items():
                    lines.append(f"{k} = {toml_str(v)}")
            lines.append("")

        out = Path(out_path)
        out.parent.mkdir(parents=True, exist_ok=True)
        fd = os.open(out, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write("\n".join(lines))


    if __name__ == "__main__":
        main()
  '';

  launcher = pkgs.writeShellScript "agent-wecom-relay-launcher" ''
    set -euo pipefail
    export PATH="${config.home.profileDirectory}/bin:/run/current-system/sw/bin:$PATH$(${windows-path})"
    runtime_dir="''${XDG_RUNTIME_DIR:-/tmp}/agent-wecom-relay"
    config_file="$runtime_dir/config.toml"
    ${render-config} \
      ${targets-json} \
      ${lib.escapeShellArg "${config.xdg.configHome}/agent-wecom-relay/bots.json"} \
      ${lib.escapeShellArg wecom-contacts-dir} \
      ${lib.escapeShellArg default-contact} \
      ${lib.escapeShellArg "${config.xdg.stateHome}/agent-wecom-relay"} \
      ${lib.escapeShellArg user-home} \
      "$config_file"
    exec ${lib.getExe relay-pkg} serve --config "$config_file"
  '';
in {
  # Reuse the existing encrypted bot credentials file (secrets/hosts/dt-w01/cc-connect.json).
  my.secrets.files.agent-wecom-relay = {
    scope = "host";
    file = "cc-connect.json";
    format = "json";
    path = "${config.xdg.configHome}/agent-wecom-relay/bots.json";
    mode = "0600";
  };

  home.packages = [relay-pkg];

  systemd.user.services.agent-wecom-relay = {
    Unit = {
      Description = "agent-wecom-relay: 企业微信智能机器人与本地编码代理中继";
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
