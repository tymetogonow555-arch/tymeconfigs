
#!/usr/bin/env bash

LAST="other"

while true; do
    if hyprctl activewindow | grep -qF "initialTitle: Counter-Strike 2"; then
        CURRENT="cs2"
    else
        CURRENT="other"
    fi

    if [[ "$CURRENT" != "$LAST" ]]; then
        if [[ "$CURRENT" == "cs2" ]]; then
            hyprctl eval 'hl.unbind("F1")' >/dev/null 2>&1
        else
            hyprctl eval 'hl.unbind("F1"); hl.bind("F1", hl.dsp.exec_cmd("/usr/bin/kitty"))' >/dev/null 2>&1
        fi

        LAST="$CURRENT"
    fi

    sleep 0.2
done
