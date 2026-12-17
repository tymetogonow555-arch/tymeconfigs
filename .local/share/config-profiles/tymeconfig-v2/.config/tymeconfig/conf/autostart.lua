local home = os.getenv("HOME")
local cfg = home .. "/.config/tymeconfig"

hl.on("hyprland.start", function()
    hl.exec_cmd(cfg .. "/scripts/autostart.sh")
end)
