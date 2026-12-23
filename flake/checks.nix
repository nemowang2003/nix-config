{
  self,
  inputs,
  ...
}: {
  perSystem = {
    pkgs,
    lib,
    ...
  }: let
    package-tests =
      lib.concatMapAttrs
      (name: package:
        lib.mapAttrs'
        (test-name: test: lib.nameValuePair "${name}-${test-name}" test)
        (package.passthru.tests or {}))
      self.packages.${pkgs.stdenv.hostPlatform.system};
    host-evaluations = lib.concatLists (
      lib.mapAttrsToList
      (hostname: host:
        [self.homeConfigurations."${host.user}@${hostname}".activationPackage.drvPath]
        ++ lib.optional host.isDarwin self.darwinConfigurations.${hostname}.config.system.build.toplevel.drvPath
        ++ lib.optional (host.isLinux && host.platform != "generic") self.nixosConfigurations.${hostname}.config.system.build.toplevel.drvPath
        ++ lib.optional (host.platform == "generic") self.genericConfigurations.${hostname}.config.system.build.activationPackage.drvPath)
      self.hosts
    );
  in {
    checks =
      package-tests
      // lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        caddy-gateway = pkgs.runCommand "caddy-gateway" {nativeBuildInputs = [pkgs.python3 pkgs.caddy];} ''
          python ${../hosts/dt-w01/home-manager/modules/tests/caddy_gateway.py} \
            ${lib.getExe pkgs.caddy} \
            ${self.homeConfigurations."nemo@dt-w01".config.xdg.configFile."caddy/Caddyfile".source}
          touch "$out"
        '';
      }
      // {
        agent-history-uv-lock = inputs.agent-history.checks.${pkgs.stdenv.hostPlatform.system}.uv-lock;
        agent-notify-uv-lock = inputs.agent-notify.checks.${pkgs.stdenv.hostPlatform.system}.uv-lock;
        agent-wecom-relay-uv-lock = inputs.agent-wecom-relay.checks.${pkgs.stdenv.hostPlatform.system}.uv-lock;
        audio-transcribe-uv-lock = inputs.audio-transcribe.checks.${pkgs.stdenv.hostPlatform.system}.uv-lock;
        llama-on-demand-cli = inputs.llama-on-demand.checks.${pkgs.stdenv.hostPlatform.system}.cli;
        llama-on-demand-unit = inputs.llama-on-demand.checks.${pkgs.stdenv.hostPlatform.system}.unit;
        agent-shared-skills = let
          valid =
            lib.all (home: let
              c = home.config;
              directories =
                lib.optionals c.programs.codex.enable (map (home: "${home}/skills") c.my.codex.home-directories)
                ++ lib.optionals c.programs.claude-code.enable (map (home: "${home}/skills") c.my.claude.home-directories)
                ++ lib.optional c.programs.antigravity-cli.enable "${c.home.homeDirectory}/.gemini/config/skills";
              files = lib.attrValues c.home.file;
            in
              lib.all (directory:
                lib.all (name: let
                  source = c.my.agents.skills.${name};
                  target = lib.removePrefix "${c.home.homeDirectory}/" "${directory}/${name}";
                in
                  lib.any (file: file.enable && file.target == target && toString file.source == toString source) files)
                (lib.attrNames c.my.agents.skills))
              directories)
            (lib.attrValues self.homeConfigurations);
        in
          assert lib.assertMsg valid "Every enabled agent home must receive each shared skill as a complete directory";
            pkgs.runCommand "agent-shared-skills" {} ''
              touch "$out"
            '';
        codex-mutable-config = let
          valid = lib.all (home: let
            c = home.config;
            codex = c.programs.codex;
            mutable-targets =
              lib.concatMap (directory:
                map (name: "${lib.removePrefix "${c.home.homeDirectory}/" directory}/${name}")
                (["config.toml"] ++ map (name: "${name}.config.toml") (lib.attrNames codex.profiles)))
              c.my.codex.home-directories;
          in
            !codex.enable || lib.all (file: !file.enable || !(lib.elem file.target mutable-targets)) (lib.attrValues c.home.file)) (lib.attrValues self.homeConfigurations);
        in
          assert lib.assertMsg valid "Codex mutable TOML files must not be installed as Home Manager symlinks";
            pkgs.runCommand "codex-mutable-config" {} ''
              touch "$out"
            '';
        host-eval = let
          untrusted-pubkeys = lib.mapAttrsToList (_: host: host.user-pubkey) (
            lib.filterAttrs (_: host: !host.trusted && host.user-pubkey != null) self.hosts
          );
          no-untrusted-in-user-pubkeys =
            lib.all (key: !(lib.elem key self.user-pubkeys)) untrusted-pubkeys;
          all-authorized-keys =
            lib.mapAttrsToList (hostname: _: self.authorized-keys-for hostname) self.hosts;
        in
          assert lib.assertMsg no-untrusted-in-user-pubkeys "Untrusted hosts must not be exported in self.user-pubkeys";
          assert builtins.deepSeq ([self.user-pubkeys all-authorized-keys] ++ host-evaluations) true;
            pkgs.runCommand "host-eval" {} ''
              touch "$out"
            '';
        claude-official-home = let
          valid = lib.all (home: let
            c = home.config;
            claude = c.programs.claude-code;
            default-dirs = ["${c.home.homeDirectory}/.claude" "${c.xdg.configHome}/claude"];
          in
            !claude.enable || !(lib.elem claude.configDir default-dirs)) (lib.attrValues self.homeConfigurations);
        in
          assert lib.assertMsg valid "The official Claude entry must not use the shared ~/.claude config directory";
            pkgs.runCommand "claude-official-home" {} ''
              touch "$out"
            '';
        claude-launcher-routing = let
          local-homes =
            lib.mapAttrsToList (hostname: host: self.homeConfigurations."${host.user}@${hostname}")
            (lib.filterAttrs (_: host: host.arch == pkgs.stdenv.hostPlatform.system) self.hosts);
          records =
            lib.concatMap (home: let
              c = home.config;
            in
              lib.optionals c.programs.claude-code.enable
              (map (directory: let
                  command =
                    if directory == c.programs.claude-code.configDir
                    then "claude"
                    else "claude-${lib.removePrefix ".claude-" (builtins.baseNameOf directory)}";
                  package =
                    if command == "claude"
                    then c.programs.claude-code.package
                    else lib.findFirst (p: lib.getName p == command) null c.home.packages;
                in {
                  script = "${package}/bin/${command}";
                  expected = directory;
                })
                c.my.claude.home-directories))
            local-homes;
          manifest = pkgs.writeText "claude-launcher-routing.json" (builtins.toJSON records);
        in
          pkgs.runCommand "claude-launcher-routing" {nativeBuildInputs = [pkgs.python314];} ''
            python - ${manifest} <<'PY'
            import json, pathlib, shlex, sys
            for entry in json.load(open(sys.argv[1])):
                text = pathlib.Path(entry["script"]).read_text()
                tokens = shlex.split(text)
                assert f"CLAUDE_CONFIG_DIR={entry['expected']}" in tokens, entry
                assert tokens[tokens.index("exec") + 1].endswith("/bin/claude"), entry
            PY
            touch "$out"
          '';
      };
  };
}
