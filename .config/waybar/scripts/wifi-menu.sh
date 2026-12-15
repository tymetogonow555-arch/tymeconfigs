#!/usr/bin/env bash

# Toggle off if already open
pkill -x rofi && exit 0

notify-send "Wi-Fi" "Scanning networks..." -t 1500
WIFI_LIST=$(nmcli -t -f IN-USE,SECURITY,SSID device wifi list --rescan auto | awk -F: '
    $3 != "" && !seen[$3]++ {
        icon = ($1 == "*") ? "󰤨 " : "󰤥 "
        lock = ($2 != "" && $2 != "--") ? " " : ""
        print icon $3 lock
    }
')

CHOSEN=$(echo -e "󰖪  Toggle Wi-Fi\n$WIFI_LIST" | rofi -dmenu -i -p "󰤨 " \
    -theme-str 'window { location: northeast; anchor: northeast; x-offset: -12px; y-offset: 52px; width: 320px; } listview { lines: 6; }')

[ -z "$CHOSEN" ] && exit 0

if [[ "$CHOSEN" == *"Toggle Wi-Fi"* ]]; then
    STATE=$(nmcli radio wifi)
    [ "$STATE" = "enabled" ] && nmcli radio wifi off || nmcli radio wifi on
    exit 0
fi

SSID=$(echo "$CHOSEN" | sed -E 's/^(󰤨 |󰤥 )//; s/ $//')

if nmcli connection show "$SSID" >/dev/null 2>&1; then
    nmcli connection up "$SSID" && notify-send "Wi-Fi" "Connected to $SSID"
else
    PASS=$(rofi -dmenu -password -p " $SSID" \
        -theme-str 'window { location: northeast; anchor: northeast; x-offset: -12px; y-offset: 52px; width: 320px; } listview { enabled: false; }')
    [ -n "$PASS" ] && nmcli device wifi connect "$SSID" password "$PASS" && notify-send "Wi-Fi" "Connected to $SSID"
fi
