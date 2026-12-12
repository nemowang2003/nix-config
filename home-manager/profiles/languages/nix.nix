{
  lib,
  pkgs,
  ...
}: {
  programs.helix.languages = {
    language = [
      {
        name = "nix";
        language-servers = ["nixd"];
        formatter = {
          command = "alejandra";
          args = [];
        };
        auto-format = true;
      }
    ];
    language-server.nixd.command = lib.getExe pkgs.nixd;
  };

  home.packages = with pkgs; [
    alejandra
    nixd
  ];
}
