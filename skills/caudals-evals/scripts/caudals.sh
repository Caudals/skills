#!/usr/bin/env bash
# Caudals API helper (https://docs.caudals.com/api). Needs bash, curl and jq.
#
#   CAUDALS_API_KEY   organization API key (caudals_sk_...), kept secret
#   CAUDALS_BASE_URL  optional. Only https://api.caudals.com or a local server
#                     (http://127.0.0.1:<port>, http://localhost:<port>) is accepted
#
# The key goes to curl on standard input, never on the command line, and is never
# printed. ~/.curlrc is ignored and redirects are not followed.
set -euo pipefail
umask 077

die() { printf 'caudals: %s\n' "$*" >&2; exit 64; }

usage() {
  cat <<'USAGE'
Usage: caudals.sh <command> [arguments]

  me                                               the key's organization and scopes
  agents                                           agents
  datasets <agent>                                 an agent's datasets
  evaluations [agent]                              evaluations, newest first
  evaluation <evaluationId>                        one evaluation
  results <evaluationId>                           every question with its verdict and scores
  run <agent> <datasetId> <idempotencyKey> [name]  start a remote evaluation (scope write)
  wait <evaluationId> <minPassRate> [timeoutSeconds]
                                                   wait for the result (default 3600 s)
                                                   exit 0 reached, 1 not reached, 3 timed out

<agent> is an id or a slug. Environment: CAUDALS_API_KEY, optional CAUDALS_BASE_URL.
USAGE
}

BASE="${CAUDALS_BASE_URL:-https://api.caudals.com}"
BASE="${BASE%/}"
if [ "$BASE" = "https://api.caudals.com" ]; then PROTO="=https"
elif [[ "$BASE" =~ ^http://(127\.0\.0\.1|localhost):[0-9]{1,5}$ ]]; then PROTO="=http"
else die "CAUDALS_BASE_URL must be https://api.caudals.com or a local server; refusing to send the key elsewhere"; fi

UUID_RE='^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$'
uuid() { [[ "${2:-}" =~ $UUID_RE ]] || die "$1 must be a UUID"; }
agent() { [[ "${1:-}" =~ ^[A-Za-z0-9_-]{1,128}$ ]] || die "agent must be an id or a slug"; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# request METHOD PATH [JSON_BODY] [IDEMPOTENCY_KEY]: sets STATUS and RETRY_AFTER, body in $TMP/body
request() {
  local -a args=(-sS --proto "$PROTO" --max-redirs 0 --connect-timeout 15 --max-time 120
    -X "$1" -o "$TMP/body" -D "$TMP/headers" -w '%{http_code}'
    -H 'Accept: application/json' -H 'User-Agent: caudals-evals-skill/2.1')
  if [ -n "${3:-}" ]; then args+=(-H 'Content-Type: application/json' --data-binary "$3"); fi
  if [ -n "${4:-}" ]; then args+=(-H "Idempotency-Key: $4"); fi
  STATUS="$(printf 'header = "Authorization: Bearer %s"\n' "$CAUDALS_API_KEY" | curl -q -K - "${args[@]}" "$BASE$2")" || die "request failed: $1 $2"
  RETRY_AFTER="$(awk 'tolower($1)=="retry-after:" {gsub("\r",""); print $2}' "$TMP/headers" | tail -n 1)"
  [[ "$RETRY_AFTER" =~ ^[0-9]+$ ]] || RETRY_AFTER=""
}

check() {
  [ "$STATUS" -lt 300 ] && return
  { printf 'caudals: HTTP %s%s\n' "$STATUS" "${RETRY_AFTER:+ (retry after $RETRY_AFTER s)}"
    jq . "$TMP/body" 2>/dev/null || cat "$TMP/body"; } >&2
  exit 1
}

get() { request GET "$1"; check; jq . "$TMP/body"; }

# every page of a list, as one array
get_all() {
  local sep='?' cursor="" page
  [[ "$1" == *\?* ]] && sep='&'
  while :; do
    request GET "$1${sep}limit=200${cursor:+&cursor=$cursor}"; check
    jq -c '.data[]' "$TMP/body" >> "$TMP/all"
    page="$(jq -r '.next_cursor // empty | @uri' "$TMP/body")"
    [ -n "$page" ] && [ "$page" != "$cursor" ] || break
    cursor="$page"
  done
  jq -s . "$TMP/all"
}

cmd="${1:-help}"
[ $# -gt 0 ] && shift
case "$cmd" in help|-h|--help) usage; exit 0 ;; esac

command -v curl >/dev/null 2>&1 || die "curl is required"
command -v jq >/dev/null 2>&1 || die "jq is required"
[[ "${CAUDALS_API_KEY:-}" =~ ^caudals_sk_[A-Za-z0-9]{40}$ ]] || die "set CAUDALS_API_KEY to a key from Settings, API keys (caudals_sk_ and 40 characters)"
: > "$TMP/all"

case "$cmd" in
  me) get /v1/me ;;
  agents) get_all /v1/agents ;;
  datasets) agent "${1:-}"; get_all "/v1/datasets?agent=$1" ;;
  evaluations)
    if [ -n "${1:-}" ]; then agent "$1"; get "/v1/evaluations?agent=$1"; else get /v1/evaluations; fi ;;
  evaluation) uuid evaluationId "${1:-}"; get "/v1/evaluations/$1" ;;
  results) uuid evaluationId "${1:-}"; get_all "/v1/evaluations/$1/results" ;;
  run)
    agent "${1:-}"; uuid datasetId "${2:-}"
    [[ "${3:-}" =~ ^[!-~]{8,200}$ ]] || die "idempotencyKey must be 8 to 200 visible ASCII characters, the same on every retry"
    request POST /v1/evaluations "$(jq -nc --arg a "$1" --arg d "$2" --arg n "${4:-}" \
      '{agent:$a,dataset:$d,mode:"remote"} + (if $n=="" then {} else {name:$n} end)')" "$3"
    check; jq . "$TMP/body" ;;
  wait)
    uuid evaluationId "${1:-}"
    [[ "${2:-}" =~ ^(0(\.[0-9]+)?|1(\.0+)?)$ ]] || die "minPassRate must be from 0 to 1, such as 0.85"
    timeout="${3:-3600}"; [[ "$timeout" =~ ^[0-9]+$ ]] || die "timeoutSeconds must be a whole number"
    deadline=$(( $(date +%s) + timeout ))
    while :; do
      request GET "/v1/evaluations/$1"
      if [ "$STATUS" = 429 ] || [ "$STATUS" -ge 500 ]; then state="HTTP $STATUS"
      else
        check; state="$(jq -r .status "$TMP/body")"
        case "$state" in completed|failed|cancelled)
          jq . "$TMP/body"
          jq -e --argjson min "$2" '.status == "completed" and .pass_rate != null and .pass_rate >= $min' "$TMP/body" >/dev/null && exit 0
          printf 'caudals: %s, pass rate under %s\n' "$state" "$2" >&2; exit 1 ;;
        esac
      fi
      pause="${RETRY_AFTER:-15}"
      if [ $(( $(date +%s) + pause )) -gt "$deadline" ]; then
        printf 'caudals: still %s after %s s\n' "$state" "$timeout" >&2; exit 3
      fi
      printf 'caudals: %s, checking again in %s s\n' "$state" "$pause" >&2
      sleep "$pause"
    done ;;
  *) usage >&2; exit 64 ;;
esac
