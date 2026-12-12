{pkgs, ...}:
pkgs.writeShellScriptBin "rdp-active" ''
  query_file=${./query.ps1}
  ${builtins.readFile ./main.sh}
''
