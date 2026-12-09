#!/usr/bin/env bash
# Functional smoke test of a deployed environment, through its public entry point.
#   BASE_URL=http://<gateway> ./tests/e2e/smoke.sh
set -uo pipefail

BASE_URL="${BASE_URL:?set BASE_URL, e.g. http://172.18.0.5}"
failures=0

# expect <description> <expected status> <curl args...>
expect() {
  local description="$1" expected="$2"
  shift 2
  local status
  status=$(curl -s -o /tmp/smoke-body -w '%{http_code}' -m 10 "$@")
  if [[ "$status" == "$expected" ]]; then
    printf '  \033[32mPASS\033[0m %-55s %s\n' "$description" "$status"
  else
    printf '  \033[31mFAIL\033[0m %-55s got %s, expected %s: %s\n' "$description" "$status" "$expected" "$(head -c 200 /tmp/smoke-body)"
    failures=$((failures + 1))
  fi
}

echo "smoke tests against $BASE_URL"

expect "list posts" 200 "$BASE_URL/posts"
expect "create post" 201 -X POST "$BASE_URL/posts" -H 'Content-Type: application/json' \
  -d '{"title":"smoke test","text":"created by tests/e2e/smoke.sh","categories":[{"name":"e2e"}]}'
id=$(grep -o '"id":[0-9]*' /tmp/smoke-body | head -1 | cut -d: -f2)
expect "get created post" 200 "$BASE_URL/posts/${id:-0}"
grep -q '"name":"e2e"' /tmp/smoke-body || { echo "  FAIL created post has no category"; failures=$((failures + 1)); }
expect "unknown post returns 404" 404 "$BASE_URL/posts/2147483647"
expect "invalid id returns 400" 400 "$BASE_URL/posts/abc"
expect "invalid payload returns 400" 400 -X POST "$BASE_URL/posts" -H 'Content-Type: application/json' -d '{"text":"no title"}'
expect "mass assignment of id is rejected" 400 -X POST "$BASE_URL/posts" -H 'Content-Type: application/json' -d '{"id":1,"title":"t","text":"t"}'
expect "oversized page is rejected" 400 "$BASE_URL/posts?limit=1000"
expect "/healthz is not exposed publicly" 404 "$BASE_URL/healthz"
expect "/metrics is not exposed publicly" 404 "$BASE_URL/metrics"

if ((failures > 0)); then
  echo "$failures smoke test(s) failed"
  exit 1
fi
echo "all smoke tests passed"
