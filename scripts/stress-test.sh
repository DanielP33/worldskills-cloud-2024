#!/bin/bash
# CPU load helper for the historical Auto Scaling Group evaluation.
# Run only on a disposable lab instance with capacity and spend limits.
# Requires stress-ng (https://github.com/ColinIanKing/stress-ng).

usage() {
  printf '%s\n' 'Usage: stress-test.sh [CPU_LOAD_PERCENT]' 'CPU load must be a whole number from 0 to 100 (default 70).'
}

if [ "${1:-}" = --help ] || [ "${1:-}" = -h ]; then
  usage
  exit 0
fi
TARGET_LOAD=${1-70}
if [ "$#" -gt 1 ] || ! [[ "$TARGET_LOAD" =~ ^([0-9]|[1-9][0-9]|100)$ ]]; then
  usage >&2
  exit 2
fi
if ! command -v stress-ng >/dev/null 2>&1 || ! command -v nproc >/dev/null 2>&1; then
  echo 'ERROR: stress-ng and nproc are required.' >&2
  exit 2
fi
CORES=$(nproc) || exit 2
if ! [[ "$CORES" =~ ^[1-9][0-9]*$ ]]; then
  echo 'ERROR: could not determine the CPU count.' >&2
  exit 2
fi

echo "Starting CPU stress at ${TARGET_LOAD}% load on $CORES cores"
echo 'Intended ASG behaviour based on actual group-average CloudWatch CPU:'
echo '  >= 75% CPU -> 3 instances'
echo '  50% <= CPU < 75% -> 2 instances'
echo '  < 50% CPU -> 1 instance (scale-in)'
echo
echo 'Warm-up period: 60 seconds'
echo 'CloudWatch detailed monitoring: 1-minute granularity'
echo 'A single instance load does not guarantee the group-average metric reaches the threshold.'
echo
echo 'Press Ctrl+C to stop; this test has no automatic timeout.'

exec stress-ng --cpu "$CORES" --cpu-method prime --cpu-load "$TARGET_LOAD"
