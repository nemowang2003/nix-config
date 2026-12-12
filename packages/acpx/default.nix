{pkgs}: let
  version = "0.24.0";
  tarball = pkgs.fetchurl {
    url = "https://github.com/openclaw/acpx/releases/download/v${version}/acpx-${version}.tgz";
    hash = "sha256-uErVq6ihL3FbfwR7OWKl+lxFbmK+/qd2ISHhA83x/18=";
  };
  src = pkgs.runCommand "acpx-${version}-src" {nativeBuildInputs = [pkgs.jq];} ''
    mkdir -p "$out"
    tar -xzf ${tarball} --strip-components=1 -C "$out"
    jq 'del(.devDependencies, .scripts.prepare, .scripts.prepack)' "$out/package.json" > "$out/package.json.tmp"
    mv "$out/package.json.tmp" "$out/package.json"
    cp ${./package-lock.json} "$out/package-lock.json"
  '';
  package = pkgs.buildNpmPackage {
    pname = "acpx";
    inherit version src;
    nodejs = pkgs.nodejs_22;
    npmDepsHash = "sha256-z41JrCtKTL5Ny0ix8LNXxgznQhb2XNtWbwPD4hjNBPI=";
    dontNpmBuild = true;
    npmFlags = ["--ignore-scripts"];

    passthru.tests = {
      build = package;
      version = pkgs.runCommand "acpx-version-test" {} ''
        ${package}/bin/acpx --version | grep -F "${version}"
        touch "$out"
      '';
    };

    meta = {
      description = "Headless CLI client for the Agent Client Protocol (ACP)";
      homepage = "https://github.com/openclaw/acpx";
      license = pkgs.lib.licenses.mit;
      mainProgram = "acpx";
    };
  };
in
  package
