local home = os.getenv("HOME")
local cfg = home .. "/.config/tymeconfig"

hl.on("hyprland.start", function()
    -- Primary tymeconfig v2 Quickshell UI
    hl.exec_cmd("sh -c 'pgrep -f \"" .. cfg .. "/quickshell/shell.qml\" >/dev/null || quickshell -d -p \"" .. cfg .. "/quickshell/shell.qml\" >/tmp/tymeconfig-v2-qs.log 2>&1'")

    -- Wallpaper, idle, and lock
    hl.exec_cmd("sh -c 'pgrep -x hyprpaper >/dev/null || hyprpaper -c \"" .. cfg .. "/hyprpaper.conf\"'")
    hl.exec_cmd("sh -c 'pgrep -x hypridle >/dev/null || hypridle -c \"" .. cfg .. "/hypridle.conf\"'")
    hl.exec_cmd("sh -c 'pgrep -x hyprlock >/dev/null || hyprlock'")

    -- Polkit + keyring + sound effects + CS2 F1 guard
    hl.exec_cmd("sh -c '[ -x /usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1 ] && (pgrep -f polkit-gnome-authentication-agent-1 >/dev/null || /usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1)'")
    hl.exec_cmd("sh -c 'pgrep -f \"/.local/bin/tyme-sfx-daemon\" >/dev/null || \"" .. home .. "/.local/bin/tyme-sfx-daemon\"'")
    hl.exec_cmd("sh -c 'pgrep -f \"kitty.sh\" >/dev/null || \"" .. cfg .. "/scripts/kitty.sh\"'")

    -- Clipboard history & IME
    hl.exec_cmd("sh -c 'command -v cliphist >/dev/null && (pgrep -f \"wl-paste --type text\" >/dev/null || wl-paste --type text --watch cliphist store)'")
    hl.exec_cmd("sh -c 'command -v cliphist >/dev/null && (pgrep -f \"wl-paste --type image\" >/dev/null || wl-paste --type image --watch cliphist store)'")
    hl.exec_cmd("sh -c 'command -v fcitx5 >/dev/null && (pgrep -x fcitx5 >/dev/null || fcitx5 -d)'")

    -- Virtual mic nodes (preserving v1 audio routing)
    hl.exec_cmd("sh -c 'pactl list short modules | grep -q \"sink_name=virt_mic\" || pactl load-module module-null-sink sink_name=virt_mic sink_properties=device.description=virt_mic'")
    hl.exec_cmd("sh -c 'pactl list short modules | grep -q \"source_name=virt_mic_mic\" || pactl load-module module-remap-source master=virt_mic.monitor source_name=virt_mic_mic source_properties=device.description=virt_mic_mic'")
end)
