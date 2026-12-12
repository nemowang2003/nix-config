{pkgs}: let
  version = "1.5.5";
  sources = {
    x86_64-linux = {
      target = "linux-amd64";
      sha256 = "8fcc5729938167cc1c6fa3c4f97e1d33220f251f8801ab104de01c5d823f114e";
    };
    aarch64-linux = {
      target = "linux-arm64";
      sha256 = "a1c1d87eb0b19e5c2887c491819f8f22917941bb3013de5bc84f9bf2cf66897a";
    };
    x86_64-darwin = {
      target = "darwin-amd64";
      sha256 = "19e7a6ac2b404dbeb9774ef60f244764172a2883ccbbcd8a6cfd52ebe79081ba";
    };
    aarch64-darwin = {
      target = "darwin-arm64";
      sha256 = "4e076abe47fc99ca518beec7f71b438683c0fe00b385dfbf4f55655092df235f";
    };
  };
  system = pkgs.stdenv.hostPlatform.system;
  info = sources.${system} or (throw "cc-connect: unsupported system ${system}");

  cc-connect = pkgs.stdenvNoCC.mkDerivation {
    pname = "cc-connect";
    inherit version;

    src = pkgs.fetchurl {
      url = "https://github.com/chenhg5/cc-connect/releases/download/v${version}/cc-connect-v${version}-${info.target}.tar.gz";
      inherit (info) sha256;
    };

    sourceRoot = ".";
    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 "cc-connect-v${version}-${info.target}" "$out/bin/cc-connect"
      runHook postInstall
    '';

    passthru.tests = {
      build = cc-connect;
      version = pkgs.runCommand "cc-connect-version-test" {} ''
        "${cc-connect}/bin/cc-connect" --version | grep -F "v${version}"
        touch "$out"
      '';
    };

    meta = with pkgs.lib; {
      description = "Bridge local AI coding agents (Codex, Claude Code, Antigravity) to messaging platforms";
      homepage = "https://github.com/chenhg5/cc-connect";
      license = licenses.mit;
      mainProgram = "cc-connect";
      platforms = builtins.attrNames sources;
    };
  };
in
  cc-connect
