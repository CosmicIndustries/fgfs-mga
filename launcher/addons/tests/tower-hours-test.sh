#!/usr/bin/env bash
# Runs tower-hours-test.nas against the clock and hours in mga-tower-hours/addon-main.nas.
# NASAL_RUN: the nasal-run binary (see career-bench-test.sh).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
src="$here/../mga-tower-hours/addon-main.nas"
work=$(mktemp -d); trap 'rm -rf -- "$work"' EXIT
sed -n '/^var imod/,/^# ---.* in the sim/p' "$src" | sed '$d' > "$work/fns.nas"
python3 -I "$here/tower-hours-cases.py" > "$work/cases.nas"
"${NASAL_RUN:-nasal-run}" --check "$src"
"${NASAL_RUN:-nasal-run}" "$here/nasal-fg-prelude.nas" "$work/fns.nas" "$work/cases.nas" "$here/tower-hours-test.nas" \
  | tee /dev/stderr | grep -q "checks passed"
