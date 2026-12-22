#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  echo "usage: $0 <post-link> [media]" >&2
  exit 2
fi

base="${TUCKAWAY_URL:-https://tuckaway.ie}"
base="${base%/}"
link="$1"
wanted="${2:-}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

retry_after_seconds() {
  awk 'tolower($0) ~ /^retry-after:/ { gsub("\r", ""); value = $2 } END { print value }' "$1"
}

header_value() {
  awk -v name="$2" 'BEGIN { target = tolower(name) ":" } tolower($0) ~ ("^" target) { sub(/^[^:]*:[[:space:]]*/, ""); gsub("\r", ""); print; exit }' "$1"
}

is_problem() {
  awk 'tolower($0) ~ /^content-type:/ && tolower($0) ~ /application\/problem\+json/ { found = 1 } END { exit !found }' "$1"
}

fail_from_response() {
  status="$1"
  headers="$2"
  body="$3"
  if [ "$status" = "429" ]; then
    retry="$(retry_after_seconds "$headers")"
    echo "retry after ${retry} seconds" >&2
    exit 1
  fi
  if is_problem "$headers"; then
    jq -r '.detail' "$body" >&2
    exit 1
  fi
  echo "request failed with HTTP $status" >&2
  exit 1
}

find_status="$(curl -sS -G -D "$tmp/find.headers" -o "$tmp/find.body" -w '%{http_code}' --data-urlencode "url=$link" "$base/api/v1/posts")"
if [ "$find_status" != "200" ]; then
  fail_from_response "$find_status" "$tmp/find.headers" "$tmp/find.body"
fi

jq -r '.media[] | "\(.kind): \(.filename)"' "$tmp/find.body"

if [ -n "$wanted" ]; then
  chosen="$(jq -c --arg kind "$wanted" '[.media[] | select(.kind == $kind)][0] // empty' "$tmp/find.body")"
else
  chosen="$(jq -c '.media[0] // empty' "$tmp/find.body")"
fi

if [ -z "$chosen" ]; then
  if [ -n "$wanted" ]; then
    echo "post has no media: $wanted" >&2
  else
    echo "post has no media" >&2
  fi
  exit 1
fi

media_url="$(printf '%s\n' "$chosen" | jq -r '.url')"
filename="$(printf '%s\n' "$chosen" | jq -r '.filename')"

case "$media_url" in
  http://*|https://*) file_url="$media_url" ;;
  *) file_url="$base$media_url" ;;
esac

file_status="$(curl -sS -D "$tmp/file.headers" -o "$tmp/file.body" -w '%{http_code}' "$file_url")"
if [ "$file_status" != "200" ]; then
  fail_from_response "$file_status" "$tmp/file.headers" "$tmp/file.body"
fi

if [ -z "$filename" ]; then
  disposition="$(header_value "$tmp/file.headers" Content-Disposition)"
  filename="$(printf '%s\n' "$disposition" | sed -n 's/.*filename="\([^"]*\)".*/\1/p')"
fi

filename="${filename##*/}"
if [ -z "$filename" ] || [ "$filename" = "." ] || [ "$filename" = ".." ]; then
  echo "missing file name in answer" >&2
  exit 1
fi

mv "$tmp/file.body" "$filename"
echo "saved $filename"
