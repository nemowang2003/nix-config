{lib}: {
  pkgs,
  pyproject-nix,
  python-set,
  root,
}: let
  project = pyproject-nix.lib.project.loadPyproject {projectRoot = root;};
  name = project.pyproject.project.name;
  scripts = project.pyproject.project.scripts;
  package = python-set.${name};
  environment = python-set.mkVirtualEnv "${name}-env" {${name} = [];};
  completions = lib.filter (script: builtins.pathExists (root + "/_${script}")) (lib.attrNames scripts);
  imports = lib.unique (map (script: lib.head (lib.splitString ":" script)) (lib.attrValues scripts));
  application =
    ((pkgs.callPackages pyproject-nix.build.util {}).mkApplication {
      inherit package;
      venv = environment;
    }).overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or []) ++ lib.optionals (completions != []) [pkgs.installShellFiles];
      postInstall =
        (old.postInstall or "")
        + lib.concatMapStrings
        (script: "\ninstallShellCompletion --zsh ${lib.escapeShellArg "${root}/_${script}"}\n")
        completions;
      meta =
        (old.meta or {})
        // project.renderers.meta {}
        // lib.optionalAttrs (builtins.length (lib.attrNames scripts) == 1) {
          mainProgram = lib.head (lib.attrNames scripts);
        };
      passthru =
        (old.passthru or {})
        // {
          python-env = environment;
          tests =
            {
              build = application;
              imports = pkgs.runCommand "${name}-imports" {} ''
                ${environment}/bin/python -c ${lib.escapeShellArg ("import " + lib.concatStringsSep ", " imports)}
                touch "$out"
              '';
            }
            // lib.optionalAttrs (builtins.pathExists (root + "/tests")) {
              unit = pkgs.runCommand "${name}-unit-tests" {} ''
                export PYTHONDONTWRITEBYTECODE=1
                ${environment}/bin/python -m unittest discover -s ${root}/tests
                touch "$out"
              '';
            };
        };
    });
in
  application
