#!/usr/bin/env bash
LAST="other"

while true; do
    if hyprctl activewindow 2>/dev/null | grep -qF "initialTitle: Counter-Strike 2"; then
        CURRENT="cs2"
    else
        CURRENT="other"
    fi

    if [[ "$CURRENT" != "$LAST" ]]; then
        if [[ "$CURRENT" == "cs2" ]]; then
            hyprctl eval 'hl.unbind("F1")' >/dev/null 2>&1 || true
        else
            hyprctl eval 'hl.unbind("F1"); hl.bind("F1", hl.dsp.exec_cmd("/usr/bin/kitty"))' >/dev/null 2>&1 || true
        fi
        LAST="$CURRENT"
    fi
    sleep 0.2
done
