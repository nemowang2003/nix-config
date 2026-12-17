{pkgs, ...}:
pkgs.writeShellScriptBin "desktop-active" ''
  query_file=${./query.ps1}
  ${builtins.readFile ./main.sh}
''
