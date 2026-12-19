#!/usr/bin/env bash
set -euo pipefail

RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}"
DISABLE_FILE="$RUNTIME_DIR/scroll-click.disabled"

if [ -e "$DISABLE_FILE" ]; then
    rm -f "$DISABLE_FILE"
    notify-send -a "Scroll Click" -t 1500 "Scroll Click" "Enabled" 2>/dev/null || true
else
    touch "$DISABLE_FILE"
    notify-send -a "Scroll Click" -t 1500 "Scroll Click" "Disabled" 2>/dev/null || true
fi
