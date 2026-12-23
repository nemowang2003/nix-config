{
  self,
  config,
  lib,
  pkgs,
  hostname,
  cfg,
  ...
}: let
  nc = lib.getExe pkgs.netcat;
  host-authorized-keys = self.authorized-keys-for hostname;
  authorized-keys = pkgs.writeText "authorized_keys" (
    if host-authorized-keys == []
    then ""
    else lib.concatStringsSep "\n" host-authorized-keys + "\n"
  );
  public-hosts = lib.filterAttrs (_: host-cfg: host-cfg.public) self.hosts;
  mk-public-secret = name: _: {
    name = "text/public-ips/${name}";
    value = {
      sopsFile = self.sops.text.public-ips-file;
      key = name;
      format = "json";
    };
  };
  mk-public-block = name: host-cfg: let
    ip = config.sops.placeholder."text/public-ips/${name}";
    route =
      if host-cfg.domestic
      then "    RemoteForward 7890 127.0.0.1:7890"
      else "    ProxyCommand ${nc} -X 5 -x 127.0.0.1:7890 %h %p";
  in ''
    Host ${name}
      HostName ${ip}
      HostKeyAlias ${name}
      User ${host-cfg.user}

    Match host ${name} exec "${nc} -z 127.0.0.1 7890"
    ${route}
  '';

  # Priority order matches OpenSSH first-match-wins: host > trusted > common > public-hosts.
  ssh-config-scopes = builtins.filter (entry: builtins.pathExists entry.path) (
    lib.optionals (cfg.age-recipient != null) [
      {
        scope = "host";
        path = self.sops.dirs.host hostname + "/ssh-config";
      }
    ]
    ++ lib.optionals (cfg.trusted && cfg.age-recipient != null) [
      {
        scope = "trusted";
        path = self.sops.dirs.trusted + "/ssh-config";
      }
    ]
    ++ lib.optionals (cfg.age-recipient != null) [
      {
        scope = "common";
        path = self.sops.dirs.common + "/ssh-config";
      }
    ]
  );

  ssh-config-secrets = builtins.listToAttrs (map (entry: {
      name = "ssh-config/${entry.scope}";
      value = {
        inherit (entry) scope;
        file = "ssh-config";
        key = "";
        format = "binary";
      };
    })
    ssh-config-scopes);

  ssh-host-blocks =
    (map (entry: config.sops.placeholder."file/ssh-config/${entry.scope}") ssh-config-scopes)
    ++ (lib.mapAttrsToList mk-public-block public-hosts);
in {
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    includes = ["${config.home.homeDirectory}/.ssh/config.d/*"];

    # When the local proxy is up, overseas hosts route through it and
    # domestic hosts get a reverse tunnel; when it is down the direct Host
    # block in the included fragment still applies.
    settings = {
      "github" = {
        header = ''Match host github.com exec "${nc} -z 127.0.0.1 7890"'';
        proxyCommand = "${nc} -X 5 -x 127.0.0.1:7890 %h %p";
        user = "git";
      };

      "Host *" = {
        serverAliveInterval = 60;
        serverAliveCountMax = 3;
        controlMaster = "auto";
        controlPath = "${config.home.homeDirectory}/.ssh/sockets/%r@%n-%p";
        controlPersist = "10m";
        updateHostKeys = false;
      };
    };
  };

  my.secrets.files = ssh-config-secrets;

  # One sops secret per public host (key = hostname). The template below is
  # rendered at activation time: placeholders become decrypted content, so
  # plaintext never enters the Nix store or the repository.
  sops.secrets = builtins.listToAttrs (lib.mapAttrsToList mk-public-secret public-hosts);

  sops.templates."ssh-hosts" = {
    path = "${config.home.homeDirectory}/.ssh/config.d/hosts";
    mode = "0600";
    content = lib.concatStringsSep "\n" ssh-host-blocks;
  };

  home.activation = {
    create-ssh-dirs = lib.hm.dag.entryAfter ["writeBoundary"] ''
      $DRY_RUN_CMD mkdir -m 700 -p $VERBOSE_ARG \
        ${config.home.homeDirectory}/.ssh/config.d \
        ${config.home.homeDirectory}/.ssh/sockets
    '';

    write-authorized-keys-file = lib.hm.dag.entryAfter ["writeBoundary"] ''
      AUTH_FILE="${config.home.homeDirectory}/.ssh/authorized_keys"

      if [ -f "$AUTH_FILE" ] && [ ! -L "$AUTH_FILE" ]; then
        $DRY_RUN_CMD mv "$AUTH_FILE" "$AUTH_FILE.$HOME_MANAGER_BACKUP_EXT"
      elif [ -L "$AUTH_FILE" ]; then
        $DRY_RUN_CMD rm -f "$AUTH_FILE"
      fi

      $DRY_RUN_CMD install -m 600 ${lib.escapeShellArg authorized-keys} "$AUTH_FILE"
    '';
  };
}
