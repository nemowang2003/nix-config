{
  config,
  pkgs,
  inputs,
  lib,
  self,
  ...
}: let
  windows-path = lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.wsl-windows-path;
in {
  imports = self.lib.collect-nix-files ./profiles ++ self.lib.collect-nix-files ./modules;

  home.stateVersion = "25.11";

  # ja2zh-srt still pins an older audio-transcribe SDK; keep its downloads in
  # the same persistent model directory as the standalone application.
  home.sessionVariables.AUDIO_TRANSCRIBE_CACHE_DIR = "${config.xdg.dataHome}/audio-transcribe/models";

  home.packages = [
    (inputs.audio-transcribe.lib.mkPackage {
      inherit pkgs;
      cudaSupport = true;
    })
    (inputs.ja2zh-srt.lib.mkPackage {
      inherit pkgs;
      cudaSupport = true;
    })
    self.packages.${pkgs.stdenv.hostPlatform.system}.desktop-active
  ];

  # zshenv covers interactive SSH shells and non-interactive SSH commands.
  # Child shells inherit the resolved PATH without querying Windows again.
  programs.zsh.envExtra = lib.mkAfter ''
    if [[ -z "''${NIX_CONFIG_WINDOWS_PATH_READY-}" ]]; then
      export PATH="$PATH$(${windows-path})"
      export NIX_CONFIG_WINDOWS_PATH_READY=1
    fi
  '';
}
