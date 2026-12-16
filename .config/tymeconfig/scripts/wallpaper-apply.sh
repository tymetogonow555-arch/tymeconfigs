#!/usr/bin/env bash
set -euo pipefail

IMG_DIR="/home/tyme/.config/tymeconfig/images"
[[ -d "$IMG_DIR" ]] || IMG_DIR="/home/tyme/.local/share/config-profiles/tymeconfigs/.config/hypr/images"
STATE_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/tyme-theme-v2.json"

arg="${1:-}"
if [[ "$arg" == "--next" || "$arg" == "--random" || -z "$arg" ]]; then
    mapfile -t WALLS < <(find -L "$IMG_DIR" -maxdepth 1 -type f \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) | sort)
    [[ ${#WALLS[@]} -eq 0 ]] && exit 1
    if [[ "$arg" == "--random" ]]; then
        WALL="${WALLS[$((RANDOM % ${#WALLS[@]}))]}"
    else
        CUR=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("wallpaper",""))' "$STATE_FILE" 2>/dev/null || true)
        WALL="${WALLS[0]}"
        for i in "${!WALLS[@]}"; do
            if [[ "${WALLS[$i]}" == "$CUR" ]]; then
                WALL="${WALLS[$(((i + 1) % ${#WALLS[@]}))]}"
                break
            fi
        done
    fi
else
    WALL="$arg"
fi

[[ -f "$WALL" ]] || exit 1

exec /home/tyme/.local/bin/tyme-v2-theme wallpaper "$WALL"
