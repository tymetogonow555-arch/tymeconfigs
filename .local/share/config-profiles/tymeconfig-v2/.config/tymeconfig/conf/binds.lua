local mainMod = "SUPER"
local home = os.getenv("HOME")
local qs_shell = home .. "/.config/tymeconfig/quickshell/shell.qml"

-- Terminal (F1 is dynamically unbound while CS2 is focused)
hl.bind("F1", hl.dsp.exec_cmd("/usr/bin/kitty"))

-- Applications
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd("/usr/bin/thunar"))
hl.bind(mainMod .. " + B", hl.dsp.exec_cmd("google-chrome-stable"))
hl.bind(mainMod .. " + CTRL + RETURN", hl.dsp.exec_cmd("rofi -show drun"))
hl.bind(mainMod .. " + SPACE", hl.dsp.exec_cmd("pkill -x rofi || /usr/bin/rofi -show drun -replace"))

-- Window controls
hl.bind(mainMod .. " + M", hl.dsp.exit())
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
hl.bind(mainMod .. " + Q", hl.dsp.window.close())
hl.bind(mainMod .. " + T", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen())
hl.bind(mainMod .. " + P", hl.dsp.window.pin())

-- Shell / Wallpaper reloads
hl.bind(mainMod .. " + SHIFT + B", hl.dsp.exec_cmd("sh -c 'quickshell kill -p " .. qs_shell .. " 2>/dev/null; sleep 0.15; setsid -f quickshell -d -p " .. qs_shell .. " >/tmp/tymeconfig-v2-qs.log 2>&1'"))
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("sh -c 'pkill -x hyprpaper 2>/dev/null; setsid -f hyprpaper -c " .. home .. "/.config/tymeconfig/hyprpaper.conf >/dev/null 2>&1'"))

-- Audio
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.4 @DEFAULT_AUDIO_SINK@ 5%+"))
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.4 @DEFAULT_AUDIO_SINK@ 5%-"))
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"))
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"))

-- Brightness
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl set 10%+"))
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 10%-"))

-- Wi-Fi & Refresh
hl.bind("XF86WLAN", hl.dsp.exec_cmd("nmcli radio wifi toggle"))
hl.bind("XF86Refresh", hl.dsp.exec_cmd("xdotool key F5"))

-- Focus
hl.bind(mainMod .. " + LEFT", hl.dsp.focus({ direction = "l" }))
hl.bind(mainMod .. " + RIGHT", hl.dsp.focus({ direction = "r" }))
hl.bind(mainMod .. " + UP", hl.dsp.focus({ direction = "u" }))
hl.bind(mainMod .. " + DOWN", hl.dsp.focus({ direction = "d" }))
hl.bind("ALT + TAB", hl.dsp.focus({ direction = "l" }))

-- Screenshot, Clipper & Color Picker
hl.bind("ALT + R", hl.dsp.exec_cmd("/usr/bin/hyprshot -m region"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd(home .. "/.config/tymeconfig/scripts/satty-shot.sh"))
hl.bind(mainMod .. " + Delete", hl.dsp.exec_cmd("python3 " .. home .. "/.config/tymeconfig/scripts/screen-recorder.py clip 60"))

-- Workspaces (Note: SUPER + K is intentionally scrapped)
hl.bind(mainMod .. " + C", hl.dsp.exec_cmd(home .. "/.config/tymeconfig/scripts/workspace-jump.sh"))
for i = 1, 10 do
    local key = i % 10
    hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end
hl.config({
    binds = {
        scroll_event_delay = 0,
    },
})

hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "r+1" }))
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "r-1" }))
hl.bind(mainMod .. " + SHIFT + mouse_down", hl.dsp.window.move({ workspace = "r+1" }))
hl.bind(mainMod .. " + SHIFT + mouse_up", hl.dsp.window.move({ workspace = "r-1" }))

-- Lock screen
hl.bind(mainMod .. " + L", hl.dsp.exec_cmd("hyprlock"))

-- tymeconfig v2 Interactive Dashboard, Command Palette & Tools
hl.bind(mainMod .. " + D", hl.dsp.exec_cmd("quickshell ipc -p " .. qs_shell .. " call dashboard toggle"))
hl.bind(mainMod .. " + Minus", hl.dsp.exec_cmd(home .. "/.local/bin/tyme-palette"))
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd(home .. "/.config/tymeconfig/scripts/cliphist-menu.sh"))
hl.bind(mainMod .. " + SHIFT + T", hl.dsp.exec_cmd(home .. "/.local/bin/tyme-v2-theme menu"))
hl.bind(mainMod .. " + SHIFT + E", hl.dsp.exec_cmd("kitty -e yazi"))

-- Language / IME cycle (synced with fcitx5)
hl.bind("ALT + Shift_L", hl.dsp.exec_cmd(home .. "/.config/tymeconfig/scripts/language.sh next"))
hl.bind("SHIFT + Alt_L", hl.dsp.exec_cmd(home .. "/.config/tymeconfig/scripts/language.sh next"))
hl.bind("ALT + Shift_R", hl.dsp.exec_cmd(home .. "/.config/tymeconfig/scripts/language.sh next"))
hl.bind("SHIFT + Alt_R", hl.dsp.exec_cmd(home .. "/.config/tymeconfig/scripts/language.sh next"))

-- Console mode (empty workspace + fullscreen kitty)
hl.bind(mainMod .. " + Home", hl.dsp.exec_cmd("/usr/bin/kitty --class kitty-console"))

-- Emergency stop pi & cua-driver
hl.bind(mainMod .. " + S", hl.dsp.exec_cmd(home .. "/.pi/agent/bin/stop-pi"))
