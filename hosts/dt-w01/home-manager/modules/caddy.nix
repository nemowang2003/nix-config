{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.my.caddy;
  mounts = lib.concatStringsSep "\n" (lib.mapAttrsToList (name: route: ''
      redir /${name} /${name}/{orig_?query} 308
      handle_path /${name}/* {
        reverse_proxy 127.0.0.1:${toString route.port} {
          ${lib.optionalString route.scope-cookies ''
        header_down Set-Cookie "(?i)(;[ ]*Path=)/" "$1/${name}/; Secure"
      ''}
        }
      }
    '')
    cfg.routes);
  caddyfile = pkgs.writeText "Caddyfile" ''
    {
      admin off
      servers {
        trusted_proxies static 127.0.0.1/32
      }
    }
    http://:${toString cfg.port} {
      bind 127.0.0.1
      ${mounts}
      handle {
        respond 404
      }
    }
  '';
in {
  options.my.caddy = {
    enable = lib.mkEnableOption "the local application gateway behind Windows Tailscale Serve";
    port = lib.mkOption {
      type = lib.types.ints.between 1 65535;
      default = 18080;
      description = "Fixed loopback port reached by Windows Tailscale Serve.";
    };
    routes = lib.mkOption {
      default = {};
      description = "Web applications mounted at /<name>/ with the prefix stripped.";
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          port = lib.mkOption {
            type = lib.types.ints.between 1 65535;
            description = "Fixed port of the HTTP backend on 127.0.0.1 (WSL or Windows).";
          };
          scope-cookies = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Scope backend Path=/ cookies to this mount and mark them Secure for the HTTPS entry.";
          };
        };
      });
    };
  };
  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = lib.all (name: builtins.match "[a-z0-9][a-z0-9-]*" name != null) (lib.attrNames cfg.routes);
        message = "my.caddy route names must contain lowercase letters, digits or hyphens.";
      }
      {
        assertion = let
          ports = [cfg.port] ++ map (route: route.port) (lib.attrValues cfg.routes);
        in
          builtins.length ports == builtins.length (lib.unique ports);
        message = "my.caddy gateway and application ports must be distinct.";
      }
    ];
    xdg.configFile."caddy/Caddyfile".source = caddyfile;
    systemd.user.services.caddy = {
      Unit.Description = "Caddy application gateway for Windows Tailscale Serve";
      Service = {
        ExecStart = "${lib.getExe pkgs.caddy} run --config ${caddyfile} --adapter caddyfile";
        Restart = "on-failure";
      };
      Install.WantedBy = ["default.target"];
    };
  };
}
