set -euo pipefail

usage() {
  cat <<'USAGE'
usage: desktop-active [--local | --rdp] [--max-idle SECONDS] [--quiet]

Check for an unlocked Windows desktop with recent input.
  --local             Only check the physical console.
  --rdp               Only check RDP sessions.
  --max-idle SECONDS  Maximum idle time in seconds (default 300, minimum 1).
  --quiet             Suppress output and skip the RDP client lookup.

Exit 0 for active, 1 for inactive, or 2 on error.
USAGE
}

quiet=0
scope=any
max_idle=300
while (( $# > 0 )); do
  case "$1" in
    --quiet) quiet=1 ;;
    --local | --rdp)
      if [[ $scope != any && $scope != "${1#--}" ]]; then
        usage >&2
        exit 2
      fi
      scope=${1#--}
      ;;
    --max-idle)
      if [[ ! ${2-} =~ ^[1-9][0-9]{0,9}$ ]] || (( $2 > 2147483647 )); then
        usage >&2
        exit 2
      fi
      max_idle=$2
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
  shift
done

if ! command -v powershell.exe >/dev/null 2>&1; then
  echo "desktop-active: powershell.exe is unavailable" >&2
  exit 2
fi

query_file=${query_file:-$(dirname -- "${BASH_SOURCE[0]}")/query.ps1}
if ! state=$(powershell.exe -NonInteractive -Command "& { $(<"$query_file") }" "$quiet" "$scope" "$max_idle" </dev/null); then
  echo "desktop-active: failed to query Windows sessions" >&2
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
    echo "desktop-active: unexpected PowerShell output: $state" >&2
    exit 2
    ;;
esac
