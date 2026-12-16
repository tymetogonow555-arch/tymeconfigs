--  _                                           __ _        ____
-- | |_ _   _ _ __ ___   ___  ___ ___  _ __  / _(_) __ _  |___ \
-- | __| | | | '_ ` _ \ / _ \/ __/ _ \| '_ \| |_| |/ _` |   __) |
-- | |_| |_| | | | | | |  __/ (_| (_) | | | |  _| | (_| |  / __/
--  \__|\__, |_| |_| |_|\___|\___\___/|_| |_|_| |_|\__, | |_____|
--      |___/                                      |___/

local home = os.getenv("HOME")
local base = home .. "/.config/tymeconfig"

package.path = base .. "/?.lua;" .. base .. "/?/init.lua;" .. package.path

require("conf.monitor")
require("conf.environments")
require("conf.cursor")
require("conf.input")
require("conf.general")
require("conf.decoration")
require("conf.animations")
require("conf.layouts")
require("conf.gestures")
require("conf.misc")
require("conf.windowrules")
require("conf.binds")
require("conf.autostart")
