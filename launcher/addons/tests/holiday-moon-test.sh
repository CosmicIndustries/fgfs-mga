#!/usr/bin/env bash
# Runs holiday-moon-test.nas against the date functions in mga-seasons/holiday-moon.nas.
# NASAL_RUN: the nasal-run binary (see career-bench-test.sh).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
src="$here/../mga-seasons/holiday-moon.nas"
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
sed -n '/^var DAYS_IN/,/^var today = func/p' "$src" | sed '$d' > "$tmp"
"${NASAL_RUN:-nasal-run}" "$here/nasal-fg-prelude.nas" "$tmp" "$here/holiday-moon-test.nas" | tee /dev/stderr | grep -q "checks passed"
