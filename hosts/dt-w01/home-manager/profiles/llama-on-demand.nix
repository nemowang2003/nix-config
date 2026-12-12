{
  config,
  inputs,
  pkgs,
  ...
}: let
  llama-package = inputs.llama-on-demand.lib.mkPackage {
    inherit pkgs;
    cudaSupport = true;
  };
in {
  my.caddy.routes.llm.port = config.services.llama-on-demand.port;
  services.llama-on-demand = {
    enable = true;
    package = llama-package;
    host = "127.0.0.1";
    port = 18081;
    settings = {
      # Windows Tailscale Serve controls remote access; local callers need no API key.
      auth_required = false;
      idle_seconds = 30;
      fit_target_mib = 1024;
      queue_timeout = 3600;
      request_timeout = 3600;
      max_queue = 128;
    };
    models.sakura = {
      path = "${config.xdg.dataHome}/llama-on-demand/models/Sakura-Galtransl-7B-v3.7-IQ4_XS.gguf";
      repo = "SakuraLLM/Sakura-GalTransl-7B-v3.7";
      file = "Sakura-Galtransl-7B-v3.7-IQ4_XS.gguf";
      options = {
        ctx-size = 4096;
        threads = 8;
        threads-batch = 8;
        flash-attn = "on";
        cache-type-k = "q8_0";
        cache-type-v = "q8_0";
      };
    };
  };
}
