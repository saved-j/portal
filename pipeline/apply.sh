#!/bin/bash
# Safe entry point for the active immutable release-source series.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CURRENT="$(<"$ROOT/pipeline/CURRENT")"
if [[ "${1:-}" == "main" ]]; then
  shift
  exec python3 "$ROOT/pipeline/main/replay.py" "$@"
fi
[[ "$CURRENT" == "0.7.84" ]] || { printf 'Unsupported current series: %s\n' "$CURRENT" >&2; exit 1; }
if [[ "${1:-}" == "0.7.84" ]]; then shift; fi
case "${1:-list}" in
  list|check|verify|apply)
    COMMAND="${1:-list}"
    if [[ $# -gt 0 ]]; then shift; fi
    exec python3 "$ROOT/pipeline/tools/series.py" "$COMMAND" "$@"
    ;;
  -h|--help|help)
    printf '%s\n' './apply.sh [0.7.84] list|check|verify|apply NEW_DIRECTORY'
    ;;
  *) printf 'Unsupported command or historical series: %s\n' "$1" >&2; exit 1 ;;
esac
