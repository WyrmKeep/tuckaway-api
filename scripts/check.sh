#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
base="${TUCKAWAY_URL:-https://tuckaway.ie}"
base="${base%/}"
work="$root/.downloads"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "$1" >&2
  exit 1
}

mapfile -t shell_files < <(find . -type f -name '*.sh' -not -path './.git/*' -not -path './.downloads/*' -not -path './.worktrees/*' | sort)
mapfile -t mjs_files < <(find . -type f -name '*.mjs' -not -path './.git/*' -not -path './.downloads/*' -not -path './.worktrees/*' | sort)
mapfile -t py_files < <(find . -type f -name '*.py' -not -path './.git/*' -not -path './.downloads/*' -not -path './.worktrees/*' | sort)
mapfile -t json_files < <(find . -type f -name '*.json' -not -path './.git/*' -not -path './.downloads/*' -not -path './.worktrees/*' | sort)

for file in "${shell_files[@]}"; do
  bash -n "$file"
done

if command -v shellcheck >/dev/null 2>&1; then
  shellcheck "${shell_files[@]}"
fi

for file in "${mjs_files[@]}"; do
  node --check "$file"
done

for file in "${py_files[@]}"; do
  PYTHONPYCACHEPREFIX="$tmp/pycache" python3 -m py_compile "$file"
done

for file in "${json_files[@]}"; do
  jq empty "$file"
done

echo "syntax: ok"

curl -fsS "$base/openapi.json" -o "$tmp/live-openapi.json"
jq -S . openapi.json > "$tmp/repo-openapi.json"
jq -S . "$tmp/live-openapi.json" > "$tmp/live-sorted.json"
if ! cmp -s "$tmp/repo-openapi.json" "$tmp/live-sorted.json"; then
  fail "openapi.json differs from live; run scripts/sync.sh"
fi

echo "openapi: matches live"

rm -rf "$work"
mkdir -p "$work"
run_count=0
last_find=-100
window_start=0
window_count=0

pace_find() {
  local now wait
  now=$SECONDS
  wait=$((3 - (now - last_find)))
  if [ "$wait" -gt 0 ]; then
    sleep "$wait"
  fi
  now=$SECONDS
  if [ "$window_start" -eq 0 ]; then
    window_start=$now
  elif [ "$window_count" -ge 12 ] && [ $((now - window_start)) -lt 61 ]; then
    sleep $((61 - (now - window_start)))
    now=$SECONDS
    window_start=$now
    window_count=0
  elif [ $((now - window_start)) -ge 61 ]; then
    window_start=$now
    window_count=0
  fi
  window_count=$((window_count + 1))
  last_find=$now
}

run_saving() {
  local label="$1"
  shift
  pace_find
  run_count=$((run_count + 1))
  local dir="$work/run-$run_count"
  mkdir -p "$dir"
  local output
  if ! output="$(cd "$dir" && "$@" 2>&1)"; then
    printf '%s\n' "$output" >&2
    fail "FAIL $label"
  fi
  mapfile -t files < <(find "$dir" -maxdepth 1 -type f | sort)
  if [ "${#files[@]}" -ne 1 ]; then
    fail "FAIL $label: expected one saved file, found ${#files[@]}"
  fi
  local file="${files[0]}"
  local bytes
  bytes="$(stat -c %s "$file")"
  if [ "$bytes" -le 0 ]; then
    fail "FAIL $label: empty file $(basename "$file")"
  fi
  if command -v ffprobe >/dev/null 2>&1; then
    local probe
    if ! probe="$(ffprobe -v error -show_entries format=format_name -of default=noprint_wrappers=1:nokey=1 "$file" 2>/dev/null)" || [ -z "$probe" ]; then
      fail "FAIL $label: ffprobe could not read $(basename "$file")"
    fi
    echo "ok $label: $(basename "$file") ($bytes bytes, ffprobe $probe)"
  else
    echo "ok $label: $(basename "$file") ($bytes bytes)"
  fi
}

run_mcp() {
  local label="$1"
  shift
  pace_find
  local output
  if ! output="$("$@")"; then
    fail "FAIL $label"
  fi
  echo "ok $label: $output"
}

tiktok="https://www.tiktok.com/@nike/video/7720322846550969613"
x_post="https://x.com/netflix/status/2008886339157037311"
instagram="https://www.instagram.com/reel/DgdEFCeAUUz/"

run_saving "curl/save.sh tiktok" "$root/examples/curl/save.sh" "$tiktok"
run_saving "curl/save.sh x audio" "$root/examples/curl/save.sh" "$x_post" audio
run_saving "curl/save.sh instagram" "$root/examples/curl/save.sh" "$instagram"

run_saving "curl/find-then-save.sh tiktok" "$root/examples/curl/find-then-save.sh" "$tiktok"
run_saving "curl/find-then-save.sh x audio" "$root/examples/curl/find-then-save.sh" "$x_post" audio
run_saving "curl/find-then-save.sh instagram" "$root/examples/curl/find-then-save.sh" "$instagram"

run_saving "javascript/save.mjs tiktok" node "$root/examples/javascript/save.mjs" "$tiktok"
run_saving "javascript/save.mjs x audio" node "$root/examples/javascript/save.mjs" "$x_post" audio
run_saving "javascript/save.mjs instagram" node "$root/examples/javascript/save.mjs" "$instagram"

run_saving "python/save.py tiktok" python3 "$root/examples/python/save.py" "$tiktok"
run_saving "python/save.py x audio" python3 "$root/examples/python/save.py" "$x_post" audio
run_saving "python/save.py instagram" python3 "$root/examples/python/save.py" "$instagram"

run_mcp "curl/mcp-find-post.sh tiktok" "$root/examples/curl/mcp-find-post.sh" "$tiktok"
run_mcp "curl/mcp-find-post.sh x" "$root/examples/curl/mcp-find-post.sh" "$x_post"
run_mcp "curl/mcp-find-post.sh instagram" "$root/examples/curl/mcp-find-post.sh" "$instagram"

echo "all checks passed"
