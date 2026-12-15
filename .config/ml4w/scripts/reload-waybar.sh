#!/usr/bin/env bash
pkill -9 waybar
sleep 0.2
waybar & disown
waybar -c ~/.config/waybar/sidebar.jsonc -s ~/.config/waybar/sidebar.css & disown
