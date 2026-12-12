{inputs, ...}: {
  perSystem = {
    pkgs,
    lib,
    system,
    ...
  }: let
    config = inputs.nixago.lib.${system}.make {
      output = ".pre-commit-config.yaml";
      format = "yaml";
      hook.mode = "copy";
      data.repos = [
        {
          repo = "local";
          hooks = [
            {
              id = "alejandra";
              name = "alejandra";
              language = "system";
              entry = lib.getExe pkgs.alejandra;
              types = ["nix"];
            }
            {
              id = "ruff-check";
              name = "ruff-check";
              language = "system";
              entry = "${lib.getExe pkgs.ruff} check --fix";
              types = ["python"];
            }
            {
              id = "ruff-format";
              name = "ruff-format";
              language = "system";
              entry = "${lib.getExe pkgs.ruff} format";
              types = ["python"];
            }
          ];
        }
      ];
    };
  in {
    devshells.default.packages = [pkgs.pre-commit];
    devshells.default.devshell.startup.pre-commit-config.text = config.shellHook;
  };
}
