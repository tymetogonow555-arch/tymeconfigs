#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}"
DISABLE_FILE="$RUNTIME_DIR/scroll-click.disabled"

# Ensure daemon is running (single-instance lock prevents duplicates)
setsid -f python3 "$SCRIPT_DIR/scroll-click.py" >/dev/null 2>&1 </dev/null

if [ -e "$DISABLE_FILE" ]; then
    rm -f "$DISABLE_FILE"
    notify-send -a "Scroll Click" -t 1500 "Scroll Click" "Enabled" 2>/dev/null || true
else
    touch "$DISABLE_FILE"
    notify-send -a "Scroll Click" -t 1500 "Scroll Click" "Disabled" 2>/dev/null || true
fi
