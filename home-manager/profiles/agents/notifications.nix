{
  self,
  config,
  pkgs,
  lib,
  cfg,
  ...
}: {
  # Per-person notification routes for agent-notify: a map of profile name to
  # both the ServerChan³ push URL and the WeCom single-chat userid. One thread
  # is bound to one profile with `agent-notify route <thread-id> <name>`;
  # unrouted threads go to `me`.
  my.secrets.files.routes = {
    scope = "common";
    file = "routes.json";
    format = "json";
    path = "${config.xdg.configHome}/agent-notify/routes.json";
    mode = "0600";
  };

  # 企业微信智能机器人凭据 for agent-wecom-relay; declared only once the
  # encrypted file exists so hosts still evaluate before the secret is added.
  # Gated on cfg.trusted: non-trusted hosts cannot decrypt the file and must
  # not fail activation trying to materialize it.
  my.secrets.files."wecom" =
    lib.mkIf (
      cfg.trusted && builtins.pathExists (self.sops.dirs.trusted + "/wecom.json")
    ) {
      scope = "trusted";
      file = "wecom.json";
      format = "json";
      path = "${config.xdg.configHome}/agent-wecom-relay/wecom.json";
      mode = "0600";
    };

  home.packages = [self.packages.${pkgs.stdenv.hostPlatform.system}.agent-notify];
}
