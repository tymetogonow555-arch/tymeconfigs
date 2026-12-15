#!/usr/bin/env bash
RT_DIR="${XDG_RUNTIME_DIR:-/tmp}"
LOCK_FILE="$RT_DIR/tyme-right-hover-daemon.lock"
META_FILE="$RT_DIR/tyme-right-hover-daemon.meta"
CUR_SIG="${HYPRLAND_INSTANCE_SIGNATURE:-}"
EWW_BIN="/home/tyme/.local/bin/eww"
REAL_EWW="/usr/bin/eww"

exec 9>"$LOCK_FILE"
if ! flock -n 9; then
  OLD_PID=""
  OLD_SIG=""
  if [ -r "$META_FILE" ]; then
    read -r OLD_PID OLD_SIG < "$META_FILE" || true
  fi
  if [ -z "$CUR_SIG" ] || [ "$OLD_SIG" = "$CUR_SIG" ]; then
    exit 0
  fi
  if [ -n "$OLD_PID" ] && [ "$OLD_PID" != "$$" ]; then
    kill "$OLD_PID" 2>/dev/null || true
    for _ in {1..20}; do
      kill -0 "$OLD_PID" 2>/dev/null || break
      sleep 0.05
    done
    kill -9 "$OLD_PID" 2>/dev/null || true
  fi
  flock -w 3 9 || exit 0
fi

printf '%s %s\n' "$$" "$CUR_SIG" > "$META_FILE"

"$EWW_BIN" daemon 9>&- >/dev/null 2>&1 || true

OPEN=0
FAILS=0
while true; do
  if [ -n "$CUR_SIG" ] && [ ! -d "$RT_DIR/hypr/$CUR_SIG" ]; then
    exit 0
  fi

  read -r MON_X MON_Y MON_W < <(
    hyprctl monitors -j 9>&- 2>/dev/null | jq -r '
      (map(select(.focused == true)) | .[0]) // .[0]
      | "\(.x // 0) \(.y // 0) \(((.width // 1920) / (.scale // 1)) | floor)"
    ' 9>&-
  )
  if [ -z "$MON_W" ]; then
    FAILS=$((FAILS + 1))
    [ "$FAILS" -ge 20 ] && exit 0
    sleep 0.25
    continue
  fi
  FAILS=0
  MON_X=${MON_X:-0}
  MON_Y=${MON_Y:-0}
  EDGE=$((MON_X + MON_W - 4))
  CLOSE_X=$((MON_X + MON_W - 455))

  IS_OPEN=0
  "$REAL_EWW" active-windows 9>&- 2>/dev/null | grep -q "right_dashboard" && IS_OPEN=1
  if [ "$IS_OPEN" -eq 0 ]; then
    OPEN=0
  fi

  read -r POS_X POS_Y < <(hyprctl cursorpos 9>&- 2>/dev/null | awk -F', ' '{print $1, $2}')
  if [ -n "$POS_X" ] && [ "$POS_X" -ge "$EDGE" ] && [ "$POS_X" -le $((MON_X + MON_W)) ]; then
    if [ "$IS_OPEN" -eq 0 ]; then
      "$EWW_BIN" open right_dashboard 9>&- >/dev/null 2>&1
    fi
    OPEN=1
  elif [ "$IS_OPEN" -eq 1 ] && [ "$OPEN" -eq 0 ] && [ -n "$POS_X" ] && [ "$POS_X" -ge "$CLOSE_X" ] && [ "$POS_X" -le $((MON_X + MON_W)) ]; then
    # Cursor entered a dashboard that was opened via Super+D; arm hover-close
    OPEN=1
  elif [ "$OPEN" -eq 1 ] && [ -n "$POS_X" ] && { [ "$POS_X" -lt "$CLOSE_X" ] || [ "$POS_X" -gt $((MON_X + MON_W)) ] || { [ "$POS_X" -lt "$EDGE" ] && [ -n "$POS_Y" ] && [ "$POS_Y" -lt $((MON_Y + 40)) ]; }; }; then
    SEARCH_OPEN=$("$REAL_EWW" get music_search_open 9>&- 2>/dev/null || echo "false")
    if [ "$SEARCH_OPEN" != "true" ] || [ "$POS_X" -lt "$((CLOSE_X - 40))" ]; then
      "$REAL_EWW" update music_search_open=false power_open=false 9>&- >/dev/null 2>&1
      "$REAL_EWW" close right_dashboard 9>&- >/dev/null 2>&1
      OPEN=0
    fi
  fi
  sleep 0.14
done
