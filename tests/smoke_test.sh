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
if curl -fsS "$URL/health" | grep -q '"status":"ok"'; then ok "health"; else fail "health"; fi
if curl -fsS "$URL/login" | grep -q "Sign in"; then ok "login page"; else fail "login page"; fi

code="$(curl -s -o /dev/null -w '%{http_code}' "$URL/api/summary")"
if [[ "$code" == "401" ]]; then ok "API refused without session (401)"; else fail "API without session returned $code"; fi

token="$(curl -fsS -c "$JAR" -b "$JAR" "$URL/api/auth/csrf" | sed -E 's/.*"token":"([^"]+)".*/\1/')"
if [[ -n "$token" ]]; then ok "CSRF token"; else fail "CSRF token"; fi

code="$(curl -s -o /dev/null -w '%{http_code}' -c "$JAR" -b "$JAR" -H 'Content-Type: application/json' \
        -d "{\"login\":\"$LOGIN\",\"password\":\"x\"}" "$URL/api/auth/login")"
if [[ "$code" == "403" ]]; then ok "login without CSRF token refused (403)"; else fail "login without CSRF returned $code"; fi

body="$(curl -s -c "$JAR" -b "$JAR" -H 'Content-Type: application/json' -H "X-CSRF-Token: $token" \
        -d "$(printf '{"login":"%s","password":"%s"}' "$LOGIN" "$PASSWORD")" "$URL/api/auth/login")"
if echo "$body" | grep -q '"login":"'"$LOGIN"'"'; then ok "login as $LOGIN"; else fail "login: $body"; fi

if curl -fsS -b "$JAR" "$URL/api/me" | grep -q '"sections"'; then ok "session (/api/me)"; else fail "session"; fi
echo "All smoke tests passed."
