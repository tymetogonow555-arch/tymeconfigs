-- Delegate Hyprland Lua entrypoint to ~/.config/tymeconfig/hyprland.lua
local home = os.getenv("HOME")
dofile(home .. "/.config/tymeconfig/hyprland.lua")

-- HyprMod managed settings
require("hyprland-gui")
