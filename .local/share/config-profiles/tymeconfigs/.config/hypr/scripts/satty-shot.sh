#!/usr/bin/env bash
[[ -f "$HOME/.local/share/tyme-theme.env" ]] && source "$HOME/.local/share/tyme-theme.env"
BORDER="${TYME_SLURP_BORDER:-#1e90ffff}"
BG="${TYME_SLURP_BG:-#0b0f1755}"
SEL="${TYME_SLURP_SEL:-#1e90ff22}"

GEOM=$(slurp -b "$BG" -c "$BORDER" -s "$SEL") || exit 0
grim -g "$GEOM" - | satty --filename - --output-filename "$HOME/Pictures/satty-$(date +%Y%m%d-%H%M%S).png"
