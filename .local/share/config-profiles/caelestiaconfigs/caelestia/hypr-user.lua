-- Match monitor setup from tymeconfigs
hl.monitor({
    output = "",
    mode = "1920x1080@144",
    position = "auto",
    scale = 1,
})

-- Keep fcitx5 IME support active in Caelestia too
hl.env("XMODIFIERS", "@im=fcitx")
hl.env("QT_IM_MODULE", "fcitx")
hl.env("SDL_IM_MODULE", "fcitx")

-- tymeconfigs binds adapted for Caelestia
hl.bind("SUPER + M", hl.dsp.exit())
hl.bind("SUPER + P", hl.dsp.layout("pseudo"))
-- SUPER + K scrapped intentionally
hl.bind("SUPER + C", hl.dsp.exec_cmd("/home/tyme/.local/share/config-profiles/tymeconfigs/.config/hypr/scripts/workspace-jump.sh"))
hl.bind("ALT + TAB", hl.dsp.focus({ direction = "l" }))
hl.bind("ALT + R", hl.dsp.exec_cmd("/usr/bin/hyprshot -m region"))
hl.bind("SUPER + SHIFT + B", hl.dsp.exec_cmd("caelestia shell -r -d"))
hl.bind("SUPER + SHIFT + W", hl.dsp.exec_cmd("caelestia wallpaper -r /home/tyme/.local/share/config-profiles/tymeconfigs/.config/hypr/images"))
hl.bind("SUPER + SHIFT + E", hl.dsp.exec_cmd("kitty -e yazi"))
hl.bind("SUPER + Home", hl.dsp.exec_cmd("/usr/bin/kitty --class kitty-console"))

-- Hardware / extra keys
hl.bind("XF86WLAN", hl.dsp.exec_cmd("nmcli radio wifi toggle"))
hl.bind("XF86Refresh", hl.dsp.exec_cmd("xdotool key F5"))

-- Language / IME cycle (fcitx5)
hl.bind("ALT + Shift_L", hl.dsp.exec_cmd("/home/tyme/.config/waybar/scripts/language.sh next"))
hl.bind("SHIFT + Alt_L", hl.dsp.exec_cmd("/home/tyme/.config/waybar/scripts/language.sh next"))
hl.bind("ALT + Shift_R", hl.dsp.exec_cmd("/home/tyme/.config/waybar/scripts/language.sh next"))
hl.bind("SHIFT + Alt_R", hl.dsp.exec_cmd("/home/tyme/.config/waybar/scripts/language.sh next"))

-- Universal Command Palette & 3-Way Switcher (v1 / v2 / Caelestia)
hl.unbind("SUPER + Minus")
hl.bind("SUPER + Minus", hl.dsp.exec_cmd("/home/tyme/.local/bin/tyme-palette"))

-- Lock screen on startup once Caelestia shell IPC is ready
hl.on("hyprland.start", function()
    hl.exec_cmd([[sh -c 'for i in $(seq 1 100); do state=$(caelestia shell lock isLocked 2>/dev/null); if [ "$state" = "false" ]; then caelestia shell lock lock; break; elif [ "$state" = "true" ]; then break; fi; sleep 0.2; done']])
end)
