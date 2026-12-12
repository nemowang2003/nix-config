{
  lib,
  pkgs,
  self,
  ...
}: let
  port = 18086;
  package = self.packages.${pkgs.stdenv.hostPlatform.system}.subsonic-middleware;
in {
  my.caddy.routes.subsonic.port = port;

  systemd.user.services.subsonic-middleware = {
    Unit.Description = "NetEase Subsonic middleware";
    Service = {
      ExecStart = "${lib.getExe package} --host 127.0.0.1 --port ${toString port}";
      Environment = [
        "SUBSONIC_AUTH=disabled"
        "SUBSONIC_MEDIA_MODE=redirect"
        "SUBSONIC_DATABASE=%S/subsonic-middleware/library.sqlite3"
      ];
      StateDirectory = "subsonic-middleware";
      StateDirectoryMode = "0700";
      UMask = "0077";
      Restart = "on-failure";
      RestartSec = "5s";
    };
    Install.WantedBy = ["default.target"];
  };
}
