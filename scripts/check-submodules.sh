#!/usr/bin/env bash
# Checks that every top-level directory containing source code is a git submodule.
# Run from anywhere inside the madbyf repo:  tests/check-submodules.sh
# Exit code 0 = pass, 1 = fail.
set -u

ROOT="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)" || exit 2
cd "$ROOT" || exit 2

IGNORE_FILE="scripts/check-submodules.ignore"   # one directory name per line, '#' comments allowed
MARKERS=(pom.xml build.gradle build.gradle.kts settings.gradle pubspec.yaml package.json Cargo.toml go.mod pyproject.toml src)

failures=0
fail() { echo "FAIL: $1"; failures=$((failures + 1)); }
pass() { echo "PASS: $1"; }

is_ignored() {
  [[ -f "$IGNORE_FILE" ]] || return 1
  grep -v '^\s*#' "$IGNORE_FILE" | sed 's/[[:space:]]*$//' | grep -qxF "$1"
}

has_source() {
  local d="$1" m
  for m in "${MARKERS[@]}"; do
    [[ -e "$d/$m" ]] && return 0
  done
  return 1
}

declared_paths=""
if [[ -f .gitmodules ]]; then
  declared_paths="$(git config -f .gitmodules --get-regexp '^submodule\..*\.path$' | awk '{print $2}')"
fi
gitlinks="$(git ls-files -s | awk '$1 == "160000" {print $4}')"

in_list() { printf '%s\n' "$2" | grep -qxF "$1"; }

# 1. Every top-level directory with source code must be a registered submodule.
for dir in */; do
  d="${dir%/}"
  [[ "$d" == .* ]] && continue
  is_ignored "$d" && continue
  has_source "$d" || continue
  if in_list "$d" "$gitlinks" && in_list "$d" "$declared_paths"; then
    pass "$d is a submodule"
  else
    in_list "$d" "$declared_paths" || echo "  - $d is not listed in .gitmodules"
    in_list "$d" "$gitlinks"       || echo "  - $d is not a submodule entry in the index"
    fail "$d contains source code but is not a submodule"
  fi
done

# 2. Every path in .gitmodules must be a submodule entry in the index.
while IFS= read -r p; do
  [[ -z "$p" ]] && continue
  in_list "$p" "$gitlinks" || fail "$p is in .gitmodules but is not a submodule entry in the index"
done <<< "$declared_paths"

if (( failures > 0 )); then
  echo "RESULT: FAILED ($failures problem(s))"
  exit 1
fi
echo "RESULT: OK"
