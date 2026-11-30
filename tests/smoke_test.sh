#!/usr/bin/env bash
# =============================================================================
#  SEWING CITY - tests/smoke_test.sh
#  Checks a running installation end to end: health, login page, login with
#  CSRF, protected API refused without a session.
#
#  Usage:  tests/smoke_test.sh <url> <login> <password>
#          tests/smoke_test.sh http://localhost:8080 admin 'the-admin-password'
# =============================================================================
set -euo pipefail

URL="${1:?url}"; LOGIN="${2:?login}"; PASSWORD="${3:?password}"
JAR="$(mktemp)"; trap 'rm -f "$JAR"' EXIT
ok()   { echo "  OK   $*"; }
fail() { echo "  FAIL $*"; exit 1; }

echo "Smoke test of $URL"
curl -fsS "$URL/health" | grep -q '"status":"ok"' && ok "health" || fail "health"
curl -fsS "$URL/login" | grep -q "Sign in" && ok "login page" || fail "login page"

code="$(curl -s -o /dev/null -w '%{http_code}' "$URL/api/summary")"
[[ "$code" == "401" ]] && ok "API refused without session (401)" || fail "API without session returned $code"

token="$(curl -fsS -c "$JAR" -b "$JAR" "$URL/api/auth/csrf" | sed -E 's/.*"token":"([^"]+)".*/\1/')"
[[ -n "$token" ]] && ok "CSRF token" || fail "CSRF token"

code="$(curl -s -o /dev/null -w '%{http_code}' -c "$JAR" -b "$JAR" -H 'Content-Type: application/json' \
        -d "{\"login\":\"$LOGIN\",\"password\":\"x\"}" "$URL/api/auth/login")"
[[ "$code" == "403" ]] && ok "login without CSRF token refused (403)" || fail "login without CSRF returned $code"

body="$(curl -s -c "$JAR" -b "$JAR" -H 'Content-Type: application/json' -H "X-CSRF-Token: $token" \
        -d "$(printf '{"login":"%s","password":"%s"}' "$LOGIN" "$PASSWORD")" "$URL/api/auth/login")"
echo "$body" | grep -q '"login":"'"$LOGIN"'"' && ok "login as $LOGIN" || fail "login: $body"

curl -fsS -b "$JAR" "$URL/api/me" | grep -q '"sections"' && ok "session (/api/me)" || fail "session"
echo "All smoke tests passed."
