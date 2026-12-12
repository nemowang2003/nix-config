{
  config,
  lib,
  pkgs,
  ...
}: let
  port = 18083;
  public-host = "dt-w01.tail8efa14.ts.net";
in {
  my.caddy.routes.dsh = {
    inherit port;
    scope-cookies = true;
  };
  home.packages = [pkgs.llm-agents.dsh];
  systemd.user.services.dsh = {
    Unit.Description = "DeepSeek Harness Linux Web backend";
    Service = {
      WorkingDirectory = config.home.homeDirectory;
      Environment = ["PATH=${lib.makeBinPath [pkgs.bash pkgs.coreutils pkgs.git pkgs.procps pkgs.ripgrep]}:${config.home.profileDirectory}/bin"];
      ExecStart = lib.escapeShellArgs [
        (lib.getExe pkgs.llm-agents.dsh)
        "--profile"
        "web"
        "--no-open"
        "--host"
        "127.0.0.1"
        "--port"
        (toString port)
        "--public-url"
        "https://${public-host}/dsh/"
        "--trusted-host"
        public-host
      ];
      Restart = "on-failure";
      RestartSec = 5;
      UMask = "0077";
    };
    Install.WantedBy = ["default.target"];
  };
}
