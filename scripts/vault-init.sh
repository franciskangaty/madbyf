#!/usr/bin/env bash
# Initialise, unseal and configure the system Vault, and write the Vault Proxy AppRole files.
# Safe to re-run. Secrets stay outside git:
#   ${VAULT_INIT_FILE:-${XDG_CONFIG_HOME:-$HOME/.config}/madbyf/vault-init.json}
#   system/vault/runtime/.env.role_id, .env.secret_id (ignored by **/.env.*)
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"

COMPOSE=(docker compose -f system/compose.yml)
STATE_DIR="${VAULT_INIT_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/madbyf}"
INIT_FILE="${VAULT_INIT_FILE:-$STATE_DIR/vault-init.json}"
RUNTIME_DIR="$ROOT/system/vault/runtime"
VAULT_API="http://127.0.0.1:8200"

vault_exec() {
  "${COMPOSE[@]}" exec -T -e VAULT_ADDR="$VAULT_API" vault vault "$@"
}

vault_token_exec() {
  local token="$1"
  shift
  "${COMPOSE[@]}" exec -T \
    -e VAULT_ADDR="$VAULT_API" \
    -e VAULT_TOKEN="$token" \
    vault vault "$@"
}

json_get() {
  python3 -c 'import json, sys
d = json.load(sys.stdin)
for k in sys.argv[1].split("."):
    d = d[int(k)] if k.isdigit() else d[k]
if isinstance(d, bool):
    print("true" if d else "false")
else:
    print(d)' "$1"
}

"${COMPOSE[@]}" up -d vault

status=""
for _ in $(seq 1 60); do
  status="$(vault_exec status -format=json 2>/dev/null || true)"
  if [[ -n "$status" ]] && printf '%s' "$status" |
    python3 -c 'import json, sys; json.load(sys.stdin)' >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

if [[ -z "$status" ]]; then
  echo "Vault did not become reachable in time." >&2
  exit 1
fi

initialized="$(printf '%s' "$status" | json_get initialized)"
if [[ "$initialized" != "true" ]]; then
  echo "Initialising Vault..."
  mkdir -p "$STATE_DIR"
  chmod 700 "$STATE_DIR"
  umask 077
  vault_exec operator init -key-shares=5 -key-threshold=3 -format=json > "$INIT_FILE.tmp"
  mv "$INIT_FILE.tmp" "$INIT_FILE"
  chmod 600 "$INIT_FILE"
fi

if [[ ! -f "$INIT_FILE" ]]; then
  echo "Vault is already initialised but $INIT_FILE is missing; cannot unseal/configure." >&2
  echo "Provide VAULT_INIT_FILE or reset the vault-data volume." >&2
  exit 1
fi

mapfile -t unseal_keys < <(
  python3 -c 'import json, sys; print("\n".join(json.load(open(sys.argv[1]))["unseal_keys_b64"]))' "$INIT_FILE"
)
root_token="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["root_token"])' "$INIT_FILE")"
threshold="${VAULT_UNSEAL_THRESHOLD:-3}"

status="$(vault_exec status -format=json 2>/dev/null || true)"
if [[ "$(printf '%s' "$status" | json_get sealed)" == "true" ]]; then
  echo "Unsealing Vault..."
  for ((i = 0; i < threshold; i++)); do
    vault_exec operator unseal "${unseal_keys[$i]}" >/dev/null
  done
fi

status="$(vault_exec status -format=json 2>/dev/null || true)"
if [[ "$(printf '%s' "$status" | json_get sealed)" == "true" ]]; then
  echo "Vault is still sealed after $threshold unseal keys." >&2
  exit 1
fi

echo "Configuring Vault..."
vault_token_exec "$root_token" secrets enable -path=secret -version=2 kv >/dev/null 2>&1 || true
vault_token_exec "$root_token" auth enable approle >/dev/null 2>&1 || true

vault_token_exec "$root_token" policy write madbyf-proxy - >/dev/null <<'HCL'
path "secret/data/*" {
  capabilities = ["read"]
}
path "secret/metadata/*" {
  capabilities = ["read", "list"]
}
path "sys/internal/ui/mounts/*" {
  capabilities = ["read"]
}
HCL

vault_token_exec "$root_token" write auth/approle/role/madbyf-proxy \
  token_policies="madbyf-proxy" \
  token_ttl="1h" \
  token_max_ttl="24h" \
  secret_id_ttl="0" \
  secret_id_num_uses=0 \
  >/dev/null

role_id="$(vault_token_exec "$root_token" read -field=role_id auth/approle/role/madbyf-proxy/role-id)"
secret_id="$(vault_token_exec "$root_token" write -f -field=secret_id auth/approle/role/madbyf-proxy/secret-id)"

mkdir -p "$RUNTIME_DIR"
chmod 700 "$RUNTIME_DIR"
umask 077
printf '%s\n' "$role_id" > "$RUNTIME_DIR/.env.role_id"
printf '%s\n' "$secret_id" > "$RUNTIME_DIR/.env.secret_id"
chmod 600 "$RUNTIME_DIR/.env.role_id" "$RUNTIME_DIR/.env.secret_id"

echo "Vault initialised, unsealed and configured; proxy AppRole written to $RUNTIME_DIR."
