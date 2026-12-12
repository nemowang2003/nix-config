{
  self,
  config,
  lib,
  pkgs,
  cfg,
  ...
}: {
  # Notification routes for agent-notify (ServerChan URLs) and authorized WeCom
  # userids (consumed by cc-connect on dt-w01 as default allow_from).
  my.secrets.files.routes = {
    scope = "common";
    file = "routes.json";
    format = "json";
    path = "${config.xdg.configHome}/agent-notify/routes.json";
    mode = "0600";
  };

  # 企业微信智能机器人凭据 for cc-connect; declared only once the encrypted file
  # exists so hosts still evaluate before the secret is added. Gated on
  # cfg.trusted: non-trusted hosts cannot decrypt the file and must not fail
  # activation trying to materialize it.
  my.secrets.files."wecom" =
    lib.mkIf (
      cfg.trusted && builtins.pathExists (self.sops.dirs.trusted + "/wecom.json")
    ) {
      scope = "trusted";
      file = "wecom.json";
      format = "json";
      path = "${config.xdg.configHome}/cc-connect/wecom.json";
      mode = "0600";
    };

  home.packages = [self.packages.${pkgs.stdenv.hostPlatform.system}.agent-notify];
}
