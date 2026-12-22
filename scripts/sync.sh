#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
base="${TUCKAWAY_URL:-https://tuckaway.ie}"
base="${base%/}"
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

curl -fsS "$base/openapi.json" | jq . > "$tmp"
mv "$tmp" "$root/openapi.json"
echo "updated openapi.json from $base/openapi.json"
