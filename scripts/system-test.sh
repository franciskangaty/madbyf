#!/usr/bin/env bash
# Full-system test: starts the system infrastructure, seeds Vault, starts each service from its prod compose profile,
# then runs the system tests of the madbyf repo (system/tests): service state and integrations among services.
# Endpoint tests of a single service stay in that service and run without any of this.
# Usage: scripts/system-test.sh [--keep] [service ...]     (default: every submodule that has a docker-compose.yml)
#   --keep   leave everything running afterwards
# Needs: docker compose and system/tests (a Maven project with the wrapper). It receives MADBYF_SERVICES and
# MADBYF_<SERVICE>_URL, for example MADBYF_AUTH_URL. Test-only values (never real secrets) come from system/test.env;
# give every service its own <SERVICE>_HTTP_PORT there.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

KEEP=0; services=()
for arg in "$@"; do case "$arg" in --keep) KEEP=1 ;; -*) echo "Unknown option $arg" >&2; exit 1 ;; *) services+=("$arg") ;; esac; done
if (( ${#services[@]} == 0 )); then
  while read -r path; do [[ -f "$path/docker-compose.yml" ]] && services+=("$path"); done < <(
    git config -f .gitmodules --get-regexp '^submodule\..*\.path$' | awk '{print $2}')
fi
(( ${#services[@]} > 0 )) || { echo "No services with a docker-compose.yml found." >&2; exit 1; }

ENVFILE=(); [[ -f system/test.env ]] && { ENVFILE=(--env-file "$PWD/system/test.env"); set -a; . system/test.env; set +a; }
ports=(); names=()
for s in "${services[@]}"; do
  n="$(basename "$s")"; n="${n#madbyf-}"; n="$(tr 'a-z-' 'A-Z_' <<<"$n")"; var="${n}_HTTP_PORT"; port="${!var:-8080}"
  for p in "${ports[@]:-}"; do [[ "$p" == "$port" ]] && { echo "Two services use port $port: set ${var} in system/test.env" >&2; exit 1; }; done
  ports+=("$port"); names+=("$n"); export "MADBYF_${n}_URL=http://localhost:$port"
done
export MADBYF_SERVICES="${services[*]}"
started=()
cleanup() {
  local rc=$?
  if (( KEEP )); then echo "Leaving the system running (--keep)."; exit $rc; fi
  for s in "${started[@]:-}"; do [[ -n "$s" ]] && docker compose -f "$s/docker-compose.yml" "${ENVFILE[@]}" --profile prod down -v || true; done
  scripts/infra.sh down -v || true
  exit $rc
}
trap cleanup EXIT

scripts/infra.sh up
scripts/vault-seed.sh --profile prod
for s in "${services[@]}"; do
  echo "== starting $s"
  started+=("$s")
  docker compose -f "$s/docker-compose.yml" "${ENVFILE[@]}" --profile prod up -d --wait
done

echo "== system tests"
(cd system/tests && ./mvnw -B -ntp verify) || { echo "Full-system tests failed" >&2; exit 1; }
echo "Full-system tests passed: ${services[*]}"
