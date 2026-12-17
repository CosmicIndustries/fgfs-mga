#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
python3 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install -r requirements.txt
echo
echo "Panel Studio dependencies installed."
echo "Launch with: ./run.sh --aircraft-root \"\$HOME/.fgfs/Aircraft\""
