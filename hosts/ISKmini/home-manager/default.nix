{
  inputs,
  pkgs,
  ...
}: {
  home.stateVersion = "25.11";

  # 共用机器不运行 rebuild，系统 nix.conf 未配置 helix.cachix.org；
  # 改用 nixpkgs 预构建的 helix，避免本地从源码编译 nightly 及全部 tree-sitter 语法。
  programs.helix.package = inputs.nixpkgs.legacyPackages.${pkgs.stdenv.hostPlatform.system}.helix;
}
