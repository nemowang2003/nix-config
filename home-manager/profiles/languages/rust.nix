{
  lib,
  pkgs,
  ...
}: let
  rust-analyzer = pkgs.rust-bin.stable.latest.rust-analyzer;
in {
  programs.helix.languages = {
    language = [
      {
        name = "rust";
        language-servers = ["rust-analyzer"];
      }
    ];
    language-server.rust-analyzer.command = lib.getExe rust-analyzer;
  };

  home.packages = [
    rust-analyzer
    (pkgs.rust-bin.stable.latest.minimal.override {
      extensions = [
        "clippy"
        "rustfmt"
        "rust-src"
      ];
    })
  ];
}
