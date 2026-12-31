#!/usr/bin/env bash
# System-wide infrastructure (vault, vault-proxy, kafka).
# Usage: scripts/infra.sh up|down|ps|logs [compose args]
#   scripts/infra.sh up    start kafka and vault, initialise/unseal/configure vault, start vault-proxy
#   scripts/infra.sh down  stop and remove containers
set -euo pipefail
ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"

cmd="${1:?usage: infra.sh up|down|ps|logs}"
shift

case "$cmd" in
  up)
    docker compose -f system/compose.yml up -d vault kafka
    scripts/vault-init.sh
    docker compose -f system/compose.yml up -d --wait vault-proxy
    ;;
  down)
    docker compose -f system/compose.yml down "$@"
    ;;
  ps|logs)
    docker compose -f system/compose.yml "$cmd" "$@"
    ;;
  *)
    echo "Unknown command: $cmd" >&2
    exit 1
    ;;
esac
