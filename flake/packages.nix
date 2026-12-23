{
  inputs,
  self,
  ...
}: {
  perSystem = {
    pkgs,
    lib,
    ...
  }: let
    subsonic-workspace = inputs.uv2nix.lib.workspace.loadWorkspace {
      workspaceRoot = inputs.subsonic-middleware;
    };
    subsonic-python-set = (pkgs.callPackage inputs.pyproject-nix.build.packages {python = pkgs.python314;}).overrideScope (
      lib.composeManyExtensions [
        inputs.pyproject-build-systems.overlays.wheel
        (subsonic-workspace.mkPyprojectOverlay {sourcePreference = "wheel";})
        (final: prev: {
          subsonic-middleware = prev.subsonic-middleware.overrideAttrs (old: {
            nativeBuildInputs = (old.nativeBuildInputs or []) ++ final.resolveBuildSystem {hatchling = [];};
          });
        })
      ]
    );
  in {
    packages =
      (inputs.haumea.lib.load {
        src = ../packages;
        inputs = {
          inherit pkgs;
        };
        loader = inputs.haumea.lib.loaders.callPackage;
        transformer = self.lib.haumea.force-shallow-transformer;
      })
      // {
        agent-history = inputs.agent-history.lib.mkPackage {inherit pkgs;};
        agent-notify = inputs.agent-notify.lib.mkPackage {inherit pkgs;};
        agent-wecom-relay = inputs.agent-wecom-relay.lib.mkPackage {inherit pkgs;};
        audio-transcribe = inputs.audio-transcribe.lib.mkPackage {inherit pkgs;};
        llama-on-demand = inputs.llama-on-demand.lib.mkPackage {inherit pkgs;};
        ja2zh-srt = inputs.ja2zh-srt.lib.mkPackage {inherit pkgs;};
        subsonic-middleware = self.lib.python-application {
          inherit pkgs;
          inherit (inputs) pyproject-nix;
          python-set = subsonic-python-set;
          root = inputs.subsonic-middleware;
        };
      };
  };
}
