#!/usr/bin/env bash
set -euo pipefail

export PATH="/home/tyme/.local/bin:/usr/local/bin:/usr/bin:$PATH"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-/home/tyme/.config}"

CFG="$XDG_CONFIG_HOME/tymeconfig"
NO_LOCK="false"
if [[ "${1:-}" == "--no-lock" ]]; then
    NO_LOCK="true"
fi

# Prevent mako from holding org.freedesktop.Notifications before Quickshell registers
pkill -x mako 2>/dev/null || true

# Primary tymeconfig v2 Quickshell UI
if ! pgrep -f '[t]ymeconfig/quickshell/shell\.qml' >/dev/null 2>&1; then
    setsid -f quickshell -d -p "$CFG/quickshell/shell.qml" >/tmp/tymeconfig-v2-qs.log 2>&1 </dev/null
fi

# Wallpaper, idle, and lock
pgrep -x hyprpaper >/dev/null 2>&1 || setsid -f hyprpaper -c "$CFG/hyprpaper.conf" >/dev/null 2>&1 </dev/null
pgrep -x hypridle >/dev/null 2>&1 || setsid -f hypridle -c "$CFG/hypridle.conf" >/dev/null 2>&1 </dev/null
if [[ "$NO_LOCK" != "true" ]]; then
    pgrep -x hyprlock >/dev/null 2>&1 || setsid -f hyprlock >/dev/null 2>&1 </dev/null
fi

# Polkit + sound effects + CS2 F1 guard
if [[ -x /usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1 ]]; then
    pgrep -f '[p]olkit-gnome-authentication-agent-1' >/dev/null 2>&1 || setsid -f /usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1 >/dev/null 2>&1 </dev/null
fi
pgrep -f '[t]yme-sfx-daemon' >/dev/null 2>&1 || setsid -f /home/tyme/.local/bin/tyme-sfx-daemon >/dev/null 2>&1 </dev/null
pgrep -f '[t]ymeconfig/scripts/kitty\.sh' >/dev/null 2>&1 || setsid -f "$CFG/scripts/kitty.sh" >/dev/null 2>&1 </dev/null

# Clipboard history & IME
if command -v cliphist >/dev/null 2>&1; then
    pgrep -f '[w]l-paste --type text' >/dev/null 2>&1 || setsid -f wl-paste --type text --watch cliphist store >/dev/null 2>&1 </dev/null
    pgrep -f '[w]l-paste --type image' >/dev/null 2>&1 || setsid -f wl-paste --type image --watch cliphist store >/dev/null 2>&1 </dev/null
fi
if command -v fcitx5 >/dev/null 2>&1; then
    pgrep -x fcitx5 >/dev/null 2>&1 || setsid -f fcitx5 -d >/dev/null 2>&1 </dev/null
fi

# 60s Replay Clipper (Super + Delete)
if command -v gpu-screen-recorder >/dev/null 2>&1; then
    python3 "$CFG/scripts/screen-recorder.py" ensure-replay 60 >/dev/null 2>&1 </dev/null &
fi

# Mouse5 + Scroll Clicking daemon
setsid -f python3 "$CFG/scripts/scroll-click.py" >/dev/null 2>&1 </dev/null

# Virtual mic nodes (wait briefly for pipewire-pulse on early boot)
(
    for _ in $(seq 1 20); do
        if pactl info >/dev/null 2>&1; then
            pactl list short modules 2>/dev/null | grep -q 'sink_name=virt_mic' || \
                pactl load-module module-null-sink sink_name=virt_mic sink_properties=device.description=virt_mic >/dev/null 2>&1 || true
            pactl list short modules 2>/dev/null | grep -q 'source_name=virt_mic_mic' || \
                pactl load-module module-remap-source master=virt_mic.monitor source_name=virt_mic_mic source_properties=device.description=virt_mic_mic >/dev/null 2>&1 || true
            break
        fi
        sleep 0.25
    done
) >/dev/null 2>&1 </dev/null &
