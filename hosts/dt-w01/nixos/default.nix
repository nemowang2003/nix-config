{cfg, ...}: {
  time.timeZone = "Asia/Shanghai";

  nix.settings = {
    substituters = ["https://cache.nixos-cuda.org/"];
    trusted-public-keys = ["cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="];
  };

  systemd = {
    # agent-wecom-relay and other local daemons run as Home Manager user services (see
    # hosts/dt-w01/home-manager/default.nix). Linger is what lets that manager
    # start at boot and keep running across WSL session teardown, e.g. for the
    # independently managed user timers as well.
    tmpfiles.rules = [
      "f /var/lib/systemd/linger/${cfg.user} 0644 root root -"
    ];
  };

  system.stateVersion = "25.05";
}
