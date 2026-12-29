#!/usr/bin/env bash
# Prints the folder of the central madbyf-ai repo (skills and standards), or tells how to get it.
# Usage: agent/find-central.sh        (from anywhere inside the service repo)
# Order: $MADBYF_AI_HOME, ../madbyf-ai (whole madbyf cloned), ./madbyf-ai (submodule or clone).
set -euo pipefail
ROOT="$(git rev-parse --show-toplevel)"
for dir in "${MADBYF_AI_HOME:-}" "$ROOT/../madbyf-ai" "$ROOT/madbyf-ai"; do
  [[ -n "$dir" && -f "$dir/skills/README.md" ]] && { cd "$dir" && pwd; exit 0; }
done
URL="$(sed -n 's/^Repo: *//p' "$ROOT/agent/central.md" | head -n1)"
PIN="$(sed -n 's/^Pinned: *//p' "$ROOT/agent/central.md" | head -n1)"
echo "Central madbyf-ai not found. Clone it next to this repo:" >&2
echo "  git clone --branch ${PIN:-<pinned tag>} ${URL:-<repo url from agent/central.md>} \"$ROOT/../madbyf-ai\"" >&2
exit 1
