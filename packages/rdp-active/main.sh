set -euo pipefail

usage() {
  cat <<'USAGE'
usage: rdp-active [--quiet]

Exit 0 when Windows reports an active RDP session, 1 when no active RDP
session exists, and 2 when the check cannot run.
Show the client name and IP address for each active session when available.

Options:
  --quiet  Suppress output and skip the client lookup. Use the exit status only.
USAGE
}

quiet=0
while (( $# > 0 )); do
  case "$1" in
    --quiet)
      quiet=1
      shift
      ;;
    --help | -h)
      usage
      exit 0
      ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
done

if ! command -v powershell.exe >/dev/null 2>&1; then
  echo "rdp-active: powershell.exe is unavailable" >&2
  exit 2
fi

query_file=${query_file:-$(dirname -- "${BASH_SOURCE[0]}")/query.ps1}
if ! state=$(powershell.exe -NonInteractive -Command "& { $(<"$query_file") }" "$quiet" </dev/null); then
  echo "rdp-active: failed to query Windows Remote Desktop sessions" >&2
  exit 2
fi

state=${state//$'\r'/}
case "$state" in
  active|active\ *)
    (( quiet )) || printf '%s\n' "$state"
    exit 0
    ;;
  inactive)
    (( quiet )) || printf 'inactive\n'
    exit 1
    ;;
  *)
    echo "rdp-active: unexpected PowerShell output: $state" >&2
    exit 2
    ;;
esac
