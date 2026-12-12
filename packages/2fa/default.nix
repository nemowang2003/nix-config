{pkgs}: let
  lib = pkgs.lib;
  python = pkgs.python314;
  package = pkgs.stdenvNoCC.mkDerivation {
    pname = "2fa";
    version = "1.0.0";
    src = ./.;

    nativeBuildInputs = [pkgs.installShellFiles];
    dontBuild = true;

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/lib/python" "$out/bin"
      cp -r src/totp "$out/lib/python/totp"
      cat > "$out/bin/2fa" <<EOF
      #!${python}/bin/python
      import sys
      sys.path.insert(0, "$out/lib/python")
      from totp import main
      sys.exit(main())
      EOF
      chmod +x "$out/bin/2fa"
      installShellCompletion --zsh _2fa
      install -Dm644 LICENSE "$out/share/licenses/2fa/LICENSE"
      runHook postInstall
    '';

    meta = {
      description = "Generate and copy TOTP codes from local 2FA keys";
      license = lib.licenses.mit;
      mainProgram = "2fa";
    };

    passthru.tests = {
      build = package;
      unit = pkgs.runCommand "2fa-unit-tests" {} ''
        export PYTHONDONTWRITEBYTECODE=1
        PYTHONPATH="${package}/lib/python" ${python}/bin/python -m unittest discover -s ${./tests}
        touch "$out"
      '';
    };
  };
in
  package
