#!/usr/bin/env bash
# Prompt for and write per-app Vault secrets, and write ignored DB credentials for compose.
# Usage: scripts/vault-seed.sh <dev|prod> [environment] [repo ...]
#   environment defaults to local.
#   repos default to every madbyf-* Spring Boot repo.
# Secret path: secret/<app>/<stage>/<environment>, one key per variable.
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"

usage() {
  echo "usage: $0 <dev|prod> [environment] [repo ...]" >&2
  exit 2
}

(( $# >= 1 )) || usage
stage="$1"
shift
[[ "$stage" == "dev" || "$stage" == "prod" ]] || usage

environment="local"
repos=()
if (( $# > 0 )); then
  if [[ "$1" == madbyf-* && -d "$ROOT/$1" ]] || [[ -d "$ROOT/madbyf-$1" ]]; then
    repos=("$@")
  else
    environment="$1"
    shift
    repos=("$@")
  fi
fi

if (( ${#repos[@]} == 0 )); then
  shopt -s nullglob
  for d in "$ROOT"/madbyf-*; do
    [[ -f "$d/src/main/resources/application.yaml" ]] && repos+=("$(basename "$d")")
  done
fi

(( ${#repos[@]} > 0 )) || {
  echo "No Spring Boot repos found." >&2
  exit 1
}

scripts/vault-init.sh

STATE_DIR="${VAULT_INIT_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/madbyf}"
INIT_FILE="${VAULT_INIT_FILE:-$STATE_DIR/vault-init.json}"
[[ -f "$INIT_FILE" ]] || {
  echo "Missing $INIT_FILE" >&2
  exit 1
}

root_token="${VAULT_ROOT_TOKEN:-$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["root_token"])' "$INIT_FILE")}"
COMPOSE=(docker compose -f system/compose.yml)
VAULT_API="http://127.0.0.1:8200"

vault_token_exec() {
  local token="$1"
  shift
  "${COMPOSE[@]}" exec -T \
    -e VAULT_ADDR="$VAULT_API" \
    -e VAULT_TOKEN="$token" \
    vault vault "$@"
}

# Variables set by the service compose files, not stored or prompted by this script.
SKIP_VARS="DB_URL VAULT_URI KAFKA_BOOTSTRAP_SERVERS DOCKER_COMPOSE_ENABLED SPRING_PROFILES_ACTIVE MADBYF_STAGE MADBYF_ENVIRONMENT SERVICE_NAME"

vars_for_repo() {
  local repo="$1"
  python3 - "$ROOT/$repo" "$stage" "$SKIP_VARS" <<'PY'
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
stage = sys.argv[2]
skip = set(sys.argv[3].split())
res = root / "src/main/resources"

if not (res / "application.yaml").exists():
    sys.exit(0)

kind = "resourceserver"
service_md = root / "agent/service.md"
if service_md.exists() and re.search(r"^- Kind:\s*authserver\s*$", service_md.read_text(), re.M):
    kind = "authserver"

files = [res / "application.yaml"]
opposite = "application-security-resource.yaml" if kind == "authserver" else "application-security-auth.yaml"
for p in sorted(res.glob("application-*.yaml")):
    if p.name in ("application-dev.yaml", "application-prod.yaml", opposite):
        continue
    files.append(p)

stage_file = res / f"application-{stage}.yaml"
if stage_file.exists():
    files.append(stage_file)

pattern = re.compile(r"\$\{([A-Z][A-Z0-9_]*)(?=[:}])")
found = set()
for p in files:
    for match in pattern.finditer(p.read_text()):
        var = match.group(1)
        if var not in skip:
            found.add(var)

for var in sorted(found):
    print(var)
PY
}

is_third_party() {
  [[ "$1" =~ ^(GOOGLE|GITHUB|FACEBOOK|MAIL)_ ]]
}

is_generated_password() {
  [[ "$1" =~ (PASSWORD|SECRET|TOKEN|PRIVATE_KEY)$ ]] && ! is_third_party "$1"
}

generate_password() {
  python3 -c 'import secrets; print(secrets.token_urlsafe(24))'
}

normalize_repo() {
  local repo="$1"
  [[ -d "$ROOT/$repo" ]] || repo="madbyf-$repo"
  [[ -d "$ROOT/$repo" ]] || {
    echo "Repo not found: $1" >&2
    exit 1
  }
  printf '%s\n' "$repo"
}

for raw_repo in "${repos[@]}"; do
  repo="$(normalize_repo "$raw_repo")"
  app="${repo#madbyf-}"
  secret_key="$app/$stage/$environment"

  echo
  echo "== $repo: secret/$secret_key"

  existing_json="$(vault_token_exec "$root_token" kv get -format=json -mount=secret "$secret_key" 2>/dev/null || true)"
  kv_existing() {
    local key="$1"
    [[ -n "$existing_json" ]] || return 0
    printf '%s' "$existing_json" | python3 -c 'import json, sys
d = json.load(sys.stdin)
print(d.get("data", {}).get("data", {}).get(sys.argv[1], ""))' "$key"
  }

  declare -A chosen=()
  assignments=()

  mapfile -t vars < <(vars_for_repo "$repo")
  for var in "${vars[@]}"; do
    existing="$(kv_existing "$var")"
    value=""

    if [[ -n "$existing" ]]; then
      read -r -p "$var [keep existing]: " value || true
      [[ -z "$value" ]] && value="$existing"
    elif is_third_party "$var"; then
      read -r -p "$var (third-party, not generated; blank to omit): " value || true
      if [[ -z "$value" ]]; then
        echo "  skipped $var"
        continue
      fi
    elif is_generated_password "$var"; then
      read -r -p "$var (blank generates a password): " value || true
      [[ -z "$value" ]] && value="$(generate_password)"
    elif [[ "$var" == "DB_USERNAME" ]]; then
      read -r -p "$var [$app]: " value || true
      [[ -z "$value" ]] && value="$app"
    else
      while true; do
        read -r -p "$var: " value || true
        [[ -n "$value" ]] && break
        echo "  value required"
      done
    fi

    chosen["$var"]="$value"
    assignments+=("$var=$value")
  done

  while true; do
    read -r -p "Extra KEY=VALUE (blank to finish): " extra || true
    [[ -z "$extra" ]] && break
    if [[ ! "$extra" =~ ^[A-Za-z_][A-Za-z0-9_.-]*=.*$ ]]; then
      echo "  expected KEY=VALUE" >&2
      continue
    fi
    key="${extra%%=*}"
    val="${extra#*=}"
    chosen["$key"]="$val"
    assignments+=("$extra")
  done

  if (( ${#assignments[@]} > 0 )); then
    vault_token_exec "$root_token" kv patch -mount=secret "$secret_key" "${assignments[@]}" >/dev/null 2>&1 || \
      vault_token_exec "$root_token" kv put -mount=secret "$secret_key" "${assignments[@]}" >/dev/null
    keys="$(printf '%s\n' "${assignments[@]%%=*}" | sort -u | paste -sd' ' -)"
    echo "secret/$secret_key: $keys"
  else
    echo "secret/$secret_key: nothing written"
  fi

  if [[ -n "${chosen[DB_USERNAME]:-}" && -n "${chosen[DB_PASSWORD]:-}" ]]; then
    env_file="$ROOT/$repo/.env"
    tmp="$(mktemp)"
    if [[ -f "$env_file" ]]; then
      grep -vE '^(DB_USERNAME|DB_PASSWORD)=' "$env_file" > "$tmp" || true
    fi
    printf 'DB_USERNAME=%s\nDB_PASSWORD=%s\n' "${chosen[DB_USERNAME]}" "${chosen[DB_PASSWORD]}" >> "$tmp"
    mv "$tmp" "$env_file"
    chmod 600 "$env_file"
    echo "wrote $repo/.env (DB_USERNAME, DB_PASSWORD)"
  fi
done
