{
  self,
  config,
  lib,
  pkgs,
  hostname,
  cfg,
  ...
}: let
  # Scan contacts/*.json across each scope accessible to this host; only
  # encrypted JSON keys are inspected, so plaintext never enters Nix evaluation.
  contact-scopes =
    [
      {
        scope = "common";
        dir = self.sops.dirs.common + "/contacts";
      }
    ]
    ++ lib.optional cfg.trusted {
      scope = "trusted";
      dir = self.sops.dirs.trusted + "/contacts";
    }
    ++ [
      {
        scope = "host";
        dir = self.sops.dirs.host hostname + "/contacts";
      }
    ];

  contacts-for-scope = {
    scope,
    dir,
  }:
    if !(builtins.pathExists dir)
    then []
    else let
      channel-files = lib.filterAttrs (
        name: type: type == "regular" && lib.hasSuffix ".json" name
      ) (builtins.readDir dir);
    in
      lib.concatLists (
        lib.mapAttrsToList (
          filename: _: let
            channel = lib.removeSuffix ".json" filename;
            tree = builtins.removeAttrs (builtins.fromJSON (builtins.readFile (dir + "/${filename}"))) ["sops"];
          in
            map (person: {
              name = "contacts/${channel}/${person}";
              value = {
                inherit scope;
                file = "contacts/${filename}";
                key = person;
                format = "json";
                path = "${config.xdg.configHome}/contacts/${channel}/${person}";
                mode = "0600";
              };
            }) (lib.attrNames tree)
        )
        channel-files
      );

  contact-secrets = builtins.listToAttrs (lib.concatMap contacts-for-scope contact-scopes);
in {
  my.secrets.files = contact-secrets;

  home.packages = [self.packages.${pkgs.stdenv.hostPlatform.system}.agent-notify];
}
