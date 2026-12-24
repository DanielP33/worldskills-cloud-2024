#!/bin/bash
# Validate expected IPv4 ICMP connectivity from cli.pdl.local in the lab.
# A ping timeout cannot prove that all traffic is denied.

usage() {
  printf '%s\n' 'Usage: route-check.sh [--expect-internet | --expect-no-internet]'
  printf '%s\n' 'The optional Internet check is skipped by default; select it only for the intended lab routing policy.'
}

if [ "$#" -eq 1 ] && [ -z "$1" ]; then
  usage >&2
  exit 2
fi
case "${1:-}" in
  '') internet=skip ;;
  --expect-internet) internet=reachable ;;
  --expect-no-internet) internet=unreachable ;;
  -h|--help) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac
if [ "$#" -gt 1 ]; then
  usage >&2
  exit 2
fi
if ! command -v ping >/dev/null 2>&1; then
  echo 'ERROR: ping is required.' >&2
  exit 2
fi

GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'
passed=0
failed=0
skipped=0

pass() {
  printf '%b\n' "${GREEN}✅ PASS${NC} - $1"
  passed=$((passed + 1))
}

fail() {
  printf '%b\n' "${RED}❌ FAIL${NC} - $1"
  failed=$((failed + 1))
}

check() {
  local ip=$1 expected=$2 label=$3 result
  ping -c 1 -W 2 "$ip" >/dev/null 2>&1
  result=$?

  # Linux iputils ping: 0 = reply, 1 = no reply, 2 = other error.
  if [ "$result" -gt 1 ]; then
    fail "$label ($ip) — ping execution error (exit $result)"
  elif [ "$expected" = reachable ] && [ "$result" -eq 0 ]; then
    pass "$label ($ip)"
  elif [ "$expected" = unreachable ] && [ "$result" -eq 1 ]; then
    pass "$label ($ip) — no ICMP reply as expected"
  else
    fail "$label ($ip) — expected $expected"
  fi
}

echo '=== Connectivity Check from cli.pdl.local ==='
echo
echo '--- Expected REACHABLE ---'
check 10.0.0.100 reachable 'srv.pdl.local (public-subnet interface)'
check 10.0.8.100 reachable 'srv.pdl.local (PRIVATE-1 interface)'
check 10.0.8.101 reachable 'cli.pdl.local (self)'
check 10.0.9.100 reachable 'srv.pdl.local (PRIVATE-2 interface)'
check 10.0.9.101 reachable 'dmzwin.pdl.local'
check 10.0.9.102 reachable 'dmzlux.pdl.local'
check 172.16.128.101 reachable 'intrawin.angra.local (via peering)'
check 172.16.128.102 reachable 'intralux.angra.local (via peering)'

echo
echo '--- Expected UNREACHABLE (network isolation) ---'
check 172.16.0.100 unreachable 'srv.angra.local (PUBLIC subnet - not in peering scope)'
check 172.16.144.100 unreachable 'srv.angra.local (PRIVATE-2 interface - not in peering scope)'
check 172.16.144.101 unreachable 'cli.angra.local (PRIVATE-2 - not in peering scope)'

echo
echo '--- Optional Internet check ---'
if [ "$internet" = skip ]; then
  echo 'SKIP - Internet expectation not selected; verify intended routing before enabling this check.'
  skipped=$((skipped + 1))
else
  check 8.8.8.8 "$internet" 'Internet (ICMP only)'
fi

printf '\n=== Check complete: %d passed, %d failed, %d skipped ===\n' "$passed" "$failed" "$skipped"
[ "$failed" -eq 0 ]
