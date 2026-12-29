#!/usr/bin/env bash
# Seeds the system Vault (dev mode) with test-only values, and changes them when needed.
#   scripts/vault-seed.sh [--profile dev]                          seed system/vault/seed/<service>/<profile>.env
#   scripts/vault-seed.sh set <service> [--profile dev] KEY=VALUE...   add or change properties
#   scripts/vault-seed.sh show <service> [--profile dev]
# Values land in secret/<service>/<profile>, which Spring Cloud Vault reads for the active profile.
# The seed files are the baseline: seeding again resets their keys. `set` is for changes while testing; for a
# permanent change edit the seed file. Test-only values: never put real secrets in the seed files.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
SEED_DIR=system/vault/seed

vault() {
  docker compose -f system/compose.yml exec -T -e VAULT_ADDR=http://127.0.0.1:8200 \
    -e "VAULT_TOKEN=${VAULT_DEV_TOKEN:-dev-only-token}" vault vault "$@"
}
write() { # service profile KEY=VALUE...  (patch keeps other keys, put creates the secret)
  local path="$1/$2"; shift 2
  vault kv patch -mount=secret "$path" "$@" >/dev/null 2>&1 || vault kv put -mount=secret "$path" "$@" >/dev/null
  echo "secret/$path: $(printf '%s\n' "$@" | cut -d= -f1 | paste -sd' ' -)"
}
valid_pairs() { for p in "$@"; do [[ "$p" =~ ^[A-Za-z_][A-Za-z0-9_.-]*=.*$ ]] || { echo "Not KEY=VALUE: $p" >&2; exit 1; }; done; }

mode=seed
case "${1:-}" in set|show) mode="$1"; shift ;; esac
service=""; profile=""; pairs=()
if [[ "$mode" != seed ]]; then service="${1:?usage: vault-seed.sh $mode <service> ...}"; shift; fi
while (( $# )); do
  case "$1" in
    --profile) profile="${2:?--profile needs a value}"; shift 2 ;;
    *) pairs+=("$1"); shift ;;
  esac
done

case "$mode" in
  set)
    (( ${#pairs[@]} > 0 )) || { echo "Give at least one KEY=VALUE" >&2; exit 1; }
    valid_pairs "${pairs[@]}"; write "$service" "${profile:-dev}" "${pairs[@]}" ;;
  show)
    vault kv get -mount=secret "$service/${profile:-dev}" ;;
  seed)
    shopt -s nullglob; seeded=0
    for file in "$SEED_DIR"/*/*.env; do
      svc="$(basename "$(dirname "$file")")"; prof="$(basename "$file" .env)"
      [[ -z "$profile" || "$profile" == "$prof" ]] || continue
      kv=(); while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "${line//[[:space:]]/}" || "$line" == \#* ]] && continue; kv+=("$line"); done < "$file"
      (( ${#kv[@]} > 0 )) || continue
      valid_pairs "${kv[@]}"; write "$svc" "$prof" "${kv[@]}"; seeded=$((seeded + 1))
    done
    (( seeded > 0 )) || { echo "Nothing to seed in $SEED_DIR (profile: ${profile:-all})" >&2; exit 1; } ;;
esac
