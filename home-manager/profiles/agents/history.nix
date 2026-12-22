{
  config,
  lib,
  pkgs,
  self,
  ...
}: let
  system = pkgs.stdenv.hostPlatform.system;
  agent-history = self.packages.${system}.agent-history;
  bin-dir = "${config.home.profileDirectory}/bin";
  toml-format = pkgs.formats.toml {};

  codex-homes =
    lib.optionals config.programs.codex.enable
    (map (home: let
        suffix = lib.removePrefix ".codex-" (baseNameOf home);
        command =
          if suffix == "openai"
          then "${bin-dir}/codex"
          else "${bin-dir}/codex-${suffix}";
      in {
        agent = "codex";
        name = suffix;
        path = home;
        inherit command;
      })
      config.my.codex.home-directories);

  claude-homes =
    lib.optionals config.programs.claude-code.enable
    (map (home: let
        suffix = lib.removePrefix ".claude-" (baseNameOf home);
        command =
          if home == config.programs.claude-code.configDir
          then "${bin-dir}/claude"
          else "${bin-dir}/claude-${suffix}";
      in {
        agent = "claude";
        name = suffix;
        path = home;
        inherit command;
      })
      config.my.claude.home-directories);

  homes = codex-homes ++ claude-homes;
in {
  home.packages = [agent-history];

  xdg.configFile."agent-history/config.toml".source = toml-format.generate "agent-history-config.toml" {
    inherit homes;
  };
}
