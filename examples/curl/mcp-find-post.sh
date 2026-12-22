#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "usage: $0 <post-link>" >&2
  exit 2
fi

base="${TUCKAWAY_URL:-https://tuckaway.ie}"
base="${base%/}"
link="$1"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

payload="$(jq -nc --arg url "$link" '{jsonrpc: "2.0", id: 1, method: "tools/call", params: {name: "find_post", arguments: {url: $url}}}')"

status="$(curl -sS -D "$tmp/headers" -o "$tmp/body" -w '%{http_code}' -X POST "$base/mcp" \
  -H 'Content-Type: application/json' \
  -H 'Accept: application/json, text/event-stream' \
  -H 'MCP-Protocol-Version: 2025-11-25' \
  --data "$payload")"

retry_after_seconds() {
  awk 'tolower($0) ~ /^retry-after:/ { gsub("\r", ""); value = $2 } END { print value }' "$1"
}

if [ "$status" = "429" ]; then
  echo "retry after $(retry_after_seconds "$tmp/headers") seconds" >&2
  exit 1
fi

if awk 'tolower($0) ~ /^content-type:/ && tolower($0) ~ /application\/problem\+json/ { found = 1 } END { exit !found }' "$tmp/headers"; then
  jq -r '.detail' "$tmp/body" >&2
  exit 1
fi

if [ "$status" != "200" ]; then
  echo "request failed with HTTP $status" >&2
  exit 1
fi

if jq -e '.error' "$tmp/body" >/dev/null 2>&1; then
  jq -r '.error.message // (.error | tostring)' "$tmp/body" >&2
  exit 1
fi

if [ "$(jq -r '.result.isError // false' "$tmp/body")" = "true" ]; then
  retry="$(jq -r '.result.structuredContent.retry_after_s // empty' "$tmp/body")"
  if [ -n "$retry" ]; then
    echo "retry after ${retry} seconds" >&2
    exit 1
  fi
  jq -r '.result.structuredContent.detail // .result.content[0].text' "$tmp/body" >&2
  exit 1
fi

jq -r '.result.structuredContent | "\(.platform) \(.kind) \(.id) by \(.handle): " + ([.media[] | "\(.kind) \(.filename)"] | join("; "))' "$tmp/body"
