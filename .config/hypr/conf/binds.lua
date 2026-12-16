local mainMod = "SUPER"

hl.bind("F1", hl.dsp.exec_cmd("kitty"))

-- Applications

hl.bind(mainMod .. " + E", hl.dsp.exec_cmd("~/.config/ml4w/settings/filemanager.sh"))

hl.bind(mainMod .. " + B", hl.dsp.exec_cmd("~/.config/ml4w/settings/browser.sh"))

hl.bind(mainMod .. " + CTRL + RETURN", hl.dsp.exec_cmd("rofi -show drun"))

hl.bind(mainMod .. " + SPACE", hl.dsp.exec_cmd("/usr/bin/rofi -show drun -replace"))

-- Pressing F1 checks if CS2 is active; if not, it opens Kitty
-- E

-- Window controls

hl.bind(mainMod .. " + M", hl.dsp.exit())

hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })

hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

hl.bind(mainMod .. " + Q", hl.dsp.window.close())

hl.bind(mainMod .. " + T", hl.dsp.window.float({ action = "toggle" }))

hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen())

hl.bind(mainMod .. " + P", hl.dsp.layout("pseudo"))

hl.bind(mainMod .. " + SHIFT + B", hl.dsp.exec_cmd("~/.config/ml4w/scripts/reload-waybar.sh"))

-- Reload hyprpaper

hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("pkill hyprpaper; hyprpaper -c /home/tyme/.config/hypr/hyprpaper.conf"))

-- Audio

hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.4 @DEFAULT_AUDIO_SINK@ 5%+"))

hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.4 @DEFAULT_AUDIO_SINK@ 5%-"))

hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"))

hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"))

-- Brightness

hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl set 10%+"))

hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 10%-"))

-- WiFi

hl.bind("XF86WLAN", hl.dsp.exec_cmd("nmcli radio wifi toggle"))

-- Refresh

hl.bind("XF86Refresh", hl.dsp.exec_cmd("xdotool key F5"))

-- Focus

hl.bind(mainMod .. " + LEFT", hl.dsp.focus({ direction = "l" }))

hl.bind(mainMod .. " + RIGHT", hl.dsp.focus({ direction = "r" }))

hl.bind(mainMod .. " + UP", hl.dsp.focus({ direction = "u" }))

hl.bind(mainMod .. " + DOWN", hl.dsp.focus({ direction = "d" }))

-- Alt+Tab

hl.bind("ALT + TAB", hl.dsp.focus({ direction = "l" }))

-- Screenshot

hl.bind("ALT + R", hl.dsp.exec_cmd("/usr/bin/hyprshot -m region"))

-- SUPER + K scrapped intentionally

-- Workspaces

local mainMod = "SUPER"

-- Switch workspaces
hl.bind(mainMod .. " + C", hl.dsp.exec_cmd("/home/tyme/.config/hypr/scripts/workspace-jump.sh"))
hl.bind(mainMod .. " + 1", hl.dsp.focus({ workspace = 1 }))
hl.bind(mainMod .. " + 2", hl.dsp.focus({ workspace = 2 }))
hl.bind(mainMod .. " + 3", hl.dsp.focus({ workspace = 3 }))
hl.bind(mainMod .. " + 4", hl.dsp.focus({ workspace = 4 }))
hl.bind(mainMod .. " + 5", hl.dsp.focus({ workspace = 5 }))
hl.bind(mainMod .. " + 6", hl.dsp.focus({ workspace = 6 }))
hl.bind(mainMod .. " + 7", hl.dsp.focus({ workspace = 7 }))
hl.bind(mainMod .. " + 8", hl.dsp.focus({ workspace = 8 }))
hl.bind(mainMod .. " + 9", hl.dsp.focus({ workspace = 9 }))
hl.bind(mainMod .. " + 0", hl.dsp.focus({ workspace = 10 }))

-- Move active window to workspace
hl.bind(mainMod .. " + SHIFT + 1", hl.dsp.window.move({ workspace = 1 }))
hl.bind(mainMod .. " + SHIFT + 2", hl.dsp.window.move({ workspace = 2 }))
hl.bind(mainMod .. " + SHIFT + 3", hl.dsp.window.move({ workspace = 3 }))
hl.bind(mainMod .. " + SHIFT + 4", hl.dsp.window.move({ workspace = 4 }))
hl.bind(mainMod .. " + SHIFT + 5", hl.dsp.window.move({ workspace = 5 }))
hl.bind(mainMod .. " + SHIFT + 6", hl.dsp.window.move({ workspace = 6 }))
hl.bind(mainMod .. " + SHIFT + 7", hl.dsp.window.move({ workspace = 7 }))
hl.bind(mainMod .. " + SHIFT + 8", hl.dsp.window.move({ workspace = 8 }))
hl.bind(mainMod .. " + SHIFT + 9", hl.dsp.window.move({ workspace = 9 }))
hl.bind(mainMod .. " + SHIFT + 0", hl.dsp.window.move({ workspace = 10 }))

-- Mouse move/resize

hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })

hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Lock screen
hl.bind(mainMod .. " + L", hl.dsp.exec_cmd("hyprlock"))

-- Tyme Rice Additions
hl.bind(mainMod .. " + D", hl.dsp.exec_cmd("eww open --toggle right_dashboard"))
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd("/home/tyme/.config/hypr/scripts/cliphist-menu.sh"))
hl.bind(mainMod .. " + SHIFT + T", hl.dsp.exec_cmd("/home/tyme/.local/bin/tyme-theme menu"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("/home/tyme/.config/hypr/scripts/satty-shot.sh"))
hl.bind(mainMod .. " + SHIFT + E", hl.dsp.exec_cmd("kitty -e yazi"))

-- Language / IME cycle (synced with fcitx5 + Waybar)
hl.bind("ALT + Shift_L", hl.dsp.exec_cmd("/home/tyme/.config/waybar/scripts/language.sh next"))
hl.bind("SHIFT + Alt_L", hl.dsp.exec_cmd("/home/tyme/.config/waybar/scripts/language.sh next"))
hl.bind("ALT + Shift_R", hl.dsp.exec_cmd("/home/tyme/.config/waybar/scripts/language.sh next"))
hl.bind("SHIFT + Alt_R", hl.dsp.exec_cmd("/home/tyme/.config/waybar/scripts/language.sh next"))

-- Console mode (empty workspace + fullscreen kitty)
hl.bind(mainMod .. " + Home", hl.dsp.exec_cmd("/usr/bin/kitty --class kitty-console"))

-- Universal Command Palette & 3-Way Switcher (v1 / v2 / Caelestia)
hl.bind(mainMod .. " + Minus", hl.dsp.exec_cmd("/home/tyme/.local/bin/tyme-palette"))
