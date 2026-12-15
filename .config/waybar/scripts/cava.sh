#!/usr/bin/env bash
bar="▁▂▃▄▅▆▇█"
dict="s/;//g;"
for ((i=0; i<${#bar}; i++)); do
    dict="${dict}s/$i/${bar:$i:1}/g;"
done

cfg="/tmp/waybar_cava_config"
cat << CAVAEOF > "$cfg"
[general]
bars = 10
framerate = 30
[input]
method = pipewire
source = auto
[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 7
CAVAEOF

pkill -f "cava -p $cfg" 2>/dev/null || true
cava -p "$cfg" 2>/dev/null | sed -u "$dict"
