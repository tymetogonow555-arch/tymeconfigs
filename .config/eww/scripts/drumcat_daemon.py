#!/usr/bin/env python3
"""Eww deflisten daemon: drives the themed Drum Cat to real-time music beats via cava."""

import os
from pathlib import Path
import signal
import subprocess
import sys
import time

CUR_DIR_FILE = Path("/tmp/tyme-drumcat/current_dir")
CAVA_CFG = Path("/tmp/eww_drumcat_cava.conf")
SVG_GEN = Path("/home/tyme/.config/eww/scripts/drumcat_svg.py")


def ensure_svgs() -> str:
    if not CUR_DIR_FILE.exists():
        subprocess.run([sys.executable, str(SVG_GEN)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    try:
        d = CUR_DIR_FILE.read_text().strip()
        if d and Path(d).is_dir():
            return d
    except Exception:
        pass
    return "/tmp/tyme-drumcat/default"


def write_cava_cfg() -> None:
    CAVA_CFG.write_text(
        """[general]
bars = 12
framerate = 30
autosens = 1

[input]
method = pipewire
source = auto

[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 100
"""
    )


def dashboard_open() -> bool:
    try:
        res = subprocess.run(["eww", "active-windows"], capture_output=True, text=True, timeout=0.6, check=False)
        return "right_dashboard" in res.stdout
    except Exception:
        return False


def audio_playing() -> bool:
    try:
        res = subprocess.run(["playerctl", "-a", "status"], capture_output=True, text=True, timeout=0.5, check=False)
        if "Playing" in res.stdout:
            return True
    except Exception:
        pass
    try:
        res = subprocess.run(["pactl", "list", "sink-inputs"], capture_output=True, text=True, timeout=0.6, check=False)
        blocks = res.stdout.split("Sink Input #")[1:]
        for blk in blocks:
            if "Corked: no" in blk and "tyme-sfx" not in blk:
                return True
    except Exception:
        pass
    return False


def emit(path: str, last: list[str]) -> None:
    if path != last[0]:
        print(path, flush=True)
        last[0] = path


def main() -> int:
    write_cava_cfg()
    cur_dir = ensure_svgs()
    last_sent = [""]
    emit(f"{cur_dir}/idle.svg", last_sent)

    cava_proc = None
    last_check = 0.0
    active = False

    base_b = 12.0
    base_m = 10.0
    prev_b = 0.0
    prev_m = 0.0
    hand = 0
    hit_until = 0.0
    cooldown_until = 0.0
    last_hit_time = 0.0
    pose = "idle"

    def cleanup(*_args):
        nonlocal cava_proc
        if cava_proc and cava_proc.poll() is None:
            cava_proc.terminate()
        raise SystemExit(0)

    signal.signal(signal.SIGTERM, cleanup)
    signal.signal(signal.SIGINT, cleanup)

    while True:
        now = time.monotonic()
        cur_dir = ensure_svgs()

        if now - last_check >= 0.45:
            last_check = now
            should_run = dashboard_open() and audio_playing()
            if should_run and not active:
                active = True
                subprocess.run(["pkill", "-f", f"cava -p {CAVA_CFG}"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
                cava_proc = subprocess.Popen(
                    ["cava", "-p", str(CAVA_CFG)],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.DEVNULL,
                    text=True,
                    bufsize=1,
                )
            elif not should_run and active:
                active = False
                if cava_proc and cava_proc.poll() is None:
                    cava_proc.terminate()
                    try:
                        cava_proc.wait(timeout=0.5)
                    except Exception:
                        cava_proc.kill()
                cava_proc = None
                pose = "idle"

        if not active or cava_proc is None or cava_proc.stdout is None:
            emit(f"{cur_dir}/idle.svg", last_sent)
            time.sleep(0.35)
            continue

        line = cava_proc.stdout.readline()
        if not line:
            active = False
            cava_proc = None
            emit(f"{cur_dir}/idle.svg", last_sent)
            time.sleep(0.2)
            continue

        parts = [int(x) for x in line.strip().rstrip(";").split(";") if x.isdigit()]
        if len(parts) < 8:
            continue

        now = time.monotonic()
        bass = sum(parts[0:3]) / 3.0
        mid = sum(parts[4:9]) / 5.0
        energy = bass + mid

        base_b = base_b * 0.90 + bass * 0.10
        base_m = base_m * 0.90 + mid * 0.10

        db = bass - prev_b
        dm = mid - prev_m
        prev_b = bass
        prev_m = mid

        if now >= cooldown_until and energy > 8.0:
            strong = (bass > max(38.0, base_b * 1.48) and mid > max(26.0, base_m * 1.32)) or (db > 22.0 and dm > 14.0)
            bass_hit = db > 8.5 or (bass > max(20.0, base_b * 1.25) and db > 2.5)
            mid_hit = dm > 7.5 or (mid > max(18.0, base_m * 1.24) and dm > 2.0)
            steady_tap = energy > 18.0 and (now - last_hit_time) > 0.42

            if strong:
                pose = "both"
                hit_until = now + 0.13
                cooldown_until = now + 0.15
                last_hit_time = now
            elif bass_hit or mid_hit or steady_tap:
                hand ^= 1
                pose = "left" if hand == 0 else "right"
                hit_until = now + 0.105
                cooldown_until = now + 0.125
                last_hit_time = now

        if now > hit_until:
            pose = "idle"

        emit(f"{cur_dir}/{pose}.svg", last_sent)


if __name__ == "__main__":
    raise SystemExit(main())
