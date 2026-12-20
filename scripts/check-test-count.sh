#!/usr/bin/env bash
# Gate: the number of tests may only go up. Fails if any test was deleted or skipped.
# Usage: swift test 2>&1 | tee test.log; scripts/check-test-count.sh test.log
set -euo pipefail
LOG="$1"
BASELINE_FILE="$(dirname "$0")/../.test-baseline"
BASELINE="$(tr -d '[:space:]' < "$BASELINE_FILE")"

RAN="$(grep -Eo 'Executed [0-9]+ tests?' "$LOG" | tail -1 | grep -Eo '[0-9]+' || echo 0)"
SKIPPED="$(grep -Eo 'with [0-9]+ tests? skipped' "$LOG" | tail -1 | grep -Eo '[0-9]+' || echo 0)"

echo "Tests run: $RAN, skipped: $SKIPPED, baseline: $BASELINE"
if [ "$SKIPPED" -gt 0 ]; then
  echo "::error::$SKIPPED test(s) were skipped. Fix them instead of skipping."; exit 1
fi
if [ "$RAN" -lt "$BASELINE" ]; then
  echo "::error::Only $RAN tests ran, fewer than the baseline of $BASELINE. Tests must not be deleted."; exit 1
fi
