{
  config,
  lib,
  pkgs,
  self,
  ...
}: let
  user-home = config.home.homeDirectory;
  windows-path = lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.wsl-windows-path;
  relay = pkgs.writeShellScript "agent-wecom-relay" ''
    export PATH="$PATH$(${windows-path})"
    exec ${lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.agent-wecom-relay} "$@"
  '';
in {
  systemd.user.services.agent-wecom-relay = {
    Unit = {
      Description = "企业微信智能机器人长连接：投递 Codex/Claude 通知，并处理 Codex 会话回复";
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
      ExecStart = lib.escapeShellArgs (
        [
          relay
          "--config"
          "${config.xdg.configHome}/agent-wecom-relay/wecom.json"
          "--codex-bin"
          (lib.getExe config.my.codex.package)
          "--windows-codex-home"
          "/mnt/c/Users/nemo/.codex"
        ]
        ++ lib.concatMap (home: ["--codex-home" home]) config.my.codex.home-directories
        ++ lib.concatMap (home: ["--claude-home" home]) config.my.claude.home-directories
      );
      Restart = "on-failure";
      RestartSec = "5s";
      KillSignal = "SIGINT";
      TimeoutStopSec = "10s";
    };
    Install.WantedBy = ["default.target"];
  };
}
