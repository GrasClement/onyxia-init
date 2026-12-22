#!/bin/bash
# Runs every tests/test_*.sh. Each one is hermetic: see tests/lib.sh.
set -u
cd "$(dirname "$0")" || exit 1
status=0
for file in test_*.sh; do
    echo "== $file"
    bash "$file" || status=1
done
[ "$status" = 0 ] && echo "all tests passed"
exit "$status"
