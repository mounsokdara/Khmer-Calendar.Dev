#!/bin/bash
set -u

LOG="${TMPDIR:-/tmp}/khmer_calendar_bg.log"
say() { echo "$(date '+%Y-%m-%dT%H:%M:%S') $*" >> "$LOG" 2>/dev/null || true; }

SELF="${BASH_SOURCE[0]:-$0}"
DIR="$(cd "$(dirname "$SELF")" && pwd)"

MAIN=""
for f in "$DIR"/*; do
  [ -f "$f" ] && [ -x "$f" ] || continue
  base="$(basename "$f")"
  case "$base" in
    khmer-calendar-bg|update-macos.sh) continue ;;
  esac
  if head -1 "$f" 2>/dev/null | grep -q '^#!'; then
    continue
  fi
  MAIN="$f"
  break
done

if [ -z "$MAIN" ]; then
  say "main app binary not found in $DIR"
  exit 2
fi

say "starting headless: $MAIN --autostart"
exec "$MAIN" --autostart
