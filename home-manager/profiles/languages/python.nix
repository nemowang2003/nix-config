{
  lib,
  pkgs,
  self,
  ...
}: {
  programs = {
    helix.languages = {
      language = [
        {
          name = "python";
          roots = ["pyproject.toml"];
          language-servers = ["ty" "ruff"];
          formatter = {
            command = "sh";
            args = ["-c" "ruff check --fix-only - | ruff format -"];
          };
          auto-format = true;
        }
      ];
      language-server = {
        ty = {
          command = lib.getExe pkgs.ty;
          args = ["server"];
        };
        ruff = {
          command = lib.getExe pkgs.ruff;
          args = ["server"];
        };
      };
    };

    ruff = {
      enable = true;
      settings = self.formatter-settings.ruff;
    };

    ty = {
      enable = true;
    };

    uv = {
      enable = true;
      settings = {
        python-downloads = "never";
        python-preference = "only-system";
      };
    };
  };

  home.shellAliases = {
    uv = "noglob uv";
    uva = "uv add";
    uvi = "uv init";
    uvl = "uv lock";
    uvlr = "uv lock --refresh";
    uvlu = "uv lock --upgrade";
    uvr = "uv run";
    uvs = "uv sync";
    uvsr = "uv sync --refresh";
    uvsu = "uv sync --upgrade";
  };
}
