#!/usr/bin/env bash
if ! command -v cliphist >/dev/null 2>&1; then
    notify-send "Clipboard" "Install cliphist first: sudo pacman -S cliphist"
    exit 1
fi

CHOICE=$(cliphist list | rofi -dmenu -i -p "󰅌 Clip"     -theme-str 'window { width: 560px; } listview { lines: 10; }')
[ -z "$CHOICE" ] && exit 0
printf '%s
' "$CHOICE" | cliphist decode | wl-copy
