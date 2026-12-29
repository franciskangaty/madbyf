#!/usr/bin/env bash
# System-wide infrastructure (vault, kafka, ...). Usage: scripts/infra.sh up|down|ps|logs [compose args]
#   scripts/infra.sh up        start and wait until healthy
#   scripts/infra.sh down      stop and remove
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
cmd="${1:?usage: infra.sh up|down|ps|logs}"; shift
case "$cmd" in
  up)   docker compose -f system/compose.yml up -d --wait "$@" ;;
  down) docker compose -f system/compose.yml down "$@" ;;
  ps|logs) docker compose -f system/compose.yml "$cmd" "$@" ;;
  *) echo "Unknown command: $cmd" >&2; exit 1 ;;
esac
