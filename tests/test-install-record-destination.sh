#!/usr/bin/env bash
# Exercise install.sh's destination backup helper without executing the installer.
set -Eeuo pipefail
REPO="$(cd -- "$(dirname -- "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf -- "$T"' EXIT
BK="$T/backup"
say() { printf '%s\n' "$*" >&2; }

# Extract the function body from the canonical installer (outer close is column 1).
source <(sed -n '/^record_destination() {/,/^}/p' "$REPO/install.sh")
grep -Fq 'BK="$SHARE/setup-backup-$(date +%Y%m%d-%H%M%S)-${BASHPID}"' "$REPO/install.sh" || {
  echo "FAIL: setup backup directory is not unique per installer process" >&2
  exit 1
}

mkdir -p "$T/targets" "$BK"
mkfifo "$T/targets/audio-device"
if record_destination "$T/targets/audio-device"; then
  echo "FAIL: FIFO destination was accepted" >&2
  exit 1
fi
[[ -p "$T/targets/audio-device" ]] || { echo "FAIL: FIFO was changed" >&2; exit 1; }
[[ ! -s "$BK/manifest" ]] || { echo "FAIL: rejected FIFO was recorded" >&2; exit 1; }

printf 'old regular file\n' > "$T/targets/config"
record_destination "$T/targets/config"
saved="$(awk -F '\t' '$1=="replaced" {print $3}' "$BK/manifest")"
[[ -n "$saved" && -f "$saved" ]] || { echo "FAIL: regular-file backup missing" >&2; exit 1; }
[[ "$(cat "$saved")" == "old regular file" ]] || { echo "FAIL: regular-file backup content differs" >&2; exit 1; }

ln -s target "$T/targets/link"
record_destination "$T/targets/link"
saved_link="$(awk -F '\t' '$1=="replaced" {p=$3} END {print p}' "$BK/manifest")"
[[ -L "$saved_link" && "$(readlink "$saved_link")" == target ]] || {
  echo "FAIL: symlink itself was not preserved" >&2
  exit 1
}
echo "Top-level installer destination backup tests passed."
