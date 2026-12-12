{
  config,
  lib,
  pkgs,
  self,
  ...
}: let
  system = pkgs.stdenv.hostPlatform.system;
  acpx = self.packages.${system}.acpx;
  codex-acp = lib.getExe pkgs.llm-agents.codex-acp;
  claude-acp = lib.getExe pkgs.llm-agents.claude-agent-acp;
  agy-bin = lib.getExe config.programs.antigravity-cli.package;
  bin-dir = "${config.home.profileDirectory}/bin";

  codex-wrappers =
    map (home: let
      suffix = lib.removePrefix ".codex-" (baseNameOf home);
      name = "codex-${suffix}";
      cmd = "acp-${name}";
    in {
      inherit name cmd;
      package = pkgs.writeShellScriptBin cmd ''
        export CODEX_HOME=${lib.escapeShellArg home}
        exec ${codex-acp} "$@"
      '';
    })
    config.my.codex.home-directories;

  claude-wrappers =
    map (home: let
      suffix = lib.removePrefix ".claude-" (baseNameOf home);
      name = "claude-${suffix}";
      cmd = "acp-${name}";
    in {
      inherit name cmd;
      package = pkgs.writeShellScriptBin cmd ''
        export CLAUDE_CONFIG_DIR=${lib.escapeShellArg home}
        ${lib.optionalString (suffix == "ccswitch") ''
          export CLAUDE_CODE_EFFORT_LEVEL="''${CLAUDE_CODE_EFFORT_LEVEL:-auto}"
          export CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS="''${CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS:-1}"
        ''}
        exec ${claude-acp} "$@"
      '';
    })
    config.my.claude.home-directories;

  agy-wrappers = lib.optional config.programs.antigravity-cli.enable {
    name = "agy";
    cmd = "acp-agy";
    package = pkgs.writeShellScriptBin "acp-agy" ''
      exec ${agy-bin} acp "$@"
    '';
  };

  all-wrappers = codex-wrappers ++ claude-wrappers ++ agy-wrappers;

  acpx-config = {
    defaultPermissions = "approve-all";
    nonInteractivePermissions = "deny";
    ttl = 30;
    agents = lib.listToAttrs (map (w:
      lib.nameValuePair w.name {
        argv = ["${bin-dir}/${w.cmd}"];
      })
    all-wrappers);
  };
in {
  home.packages = [acpx] ++ map (w: w.package) all-wrappers;

  home.file.".acpx/config.json".text = builtins.toJSON acpx-config;
}
