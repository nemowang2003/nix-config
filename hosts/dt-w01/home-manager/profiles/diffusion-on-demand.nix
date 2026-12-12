{
  config,
  inputs,
  pkgs,
  ...
}: let
  diffusion-package = inputs.diffusion.lib.mkPackage {
    inherit pkgs;
    driverPath = "/usr/lib/wsl/lib:/run/opengl-driver/lib";
  };
in {
  imports = [inputs.diffusion.homeManagerModules.default];
  my.caddy.routes.diffusion.port = config.services.diffusion-on-demand.port;
  services.diffusion-on-demand = {
    enable = true;
    package = diffusion-package;
    host = "127.0.0.1";
    port = 18082;
    settings = {
      # Windows Tailscale Serve controls remote access; local callers need no API key.
      auth_required = false;
      root_path = "/diffusion";
      idle_seconds = 300;
      model = "${config.xdg.dataHome}/diffusion-on-demand/models/WAI-NSFW-Illustrious-v17.0.safetensors";
      offload = "model";
      queue_timeout = 3600;
      request_timeout = 3600;
      max_queue = 16;
    };
  };
}
