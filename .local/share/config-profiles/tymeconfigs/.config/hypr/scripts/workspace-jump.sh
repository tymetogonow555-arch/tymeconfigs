#!/usr/bin/env bash
set -euo pipefail

# Toggle off if already open
if pkill -x rofi >/dev/null 2>&1; then
    exit 0
fi

ACTIVE_WS=""
OPEN_WS=""
if command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    ACTIVE_WS=$(hyprctl activeworkspace -j 2>/dev/null | jq -r '.id // empty' || true)
    OPEN_WS=$(hyprctl workspaces -j 2>/dev/null | jq -r '[.[].id | select(. > 0)] | sort | map(tostring) | join(", ")' || true)
fi

MESG="Enter any workspace number (1+)"
if [ -n "$ACTIVE_WS" ] && [ -n "$OPEN_WS" ]; then
    MESG="Active: <b>${ACTIVE_WS}</b>  •  Open: ${OPEN_WS}"
elif [ -n "$ACTIVE_WS" ]; then
    MESG="Active: <b>${ACTIVE_WS}</b>"
fi

THEME_ARG=()
if [ -f "/home/tyme/.config/rofi/workspace-jump.rasi" ]; then
    THEME_ARG=(-theme "/home/tyme/.config/rofi/workspace-jump.rasi")
else
    THEME_ARG=(-theme-str 'window { width: 420px; } mainbox { children: [inputbar, message]; spacing: 10px; } inputbar { margin: 0px; } entry { placeholder: "Workspace # (no limit)..."; }')
fi

RAW=$(rofi -dmenu -p "  WS" -mesg "$MESG" "${THEME_ARG[@]}" </dev/null || true)
WS=$(printf '%s' "$RAW" | tr -d '[:space:]')
[ -z "$WS" ] && exit 0

# Strip leading zeros
WS="${WS#"${WS%%[!0]*}"}"

if [[ ! "$WS" =~ ^[1-9][0-9]*$ ]]; then
    command -v notify-send >/dev/null 2>&1 && notify-send "Workspace Jump" "Enter a positive workspace number (1+)" -t 2000
    exit 1
fi

if ! hyprctl eval "hl.dispatch(hl.dsp.focus({ workspace = $WS }))" >/dev/null 2>&1; then
    hyprctl dispatch workspace "$WS" >/dev/null
fi
