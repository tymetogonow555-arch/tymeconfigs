#!/usr/bin/env python3
"""Backend controller for the Quickshell Screen Recorder tab."""

import json
import os
import signal
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path

STATE_PATH = Path.home() / ".local" / "state" / "tyme-recorder.json"
RECORDINGS_DIR = Path.home() / "Videos" / "Recordings"


def ensure_dirs() -> None:
    STATE_PATH.parent.mkdir(parents=True, exist_ok=True)
    RECORDINGS_DIR.mkdir(parents=True, exist_ok=True)


def pid_alive(pid: int) -> bool:
    if not pid or pid <= 0:
        return False
    try:
        os.kill(pid, 0)
        return True
    except OSError:
        return False


def load_state() -> dict:
    if not STATE_PATH.exists():
        return {}
    try:
        data = json.loads(STATE_PATH.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            return data
    except Exception:
        pass
    return {}


def save_state(state: dict) -> None:
    ensure_dirs()
    STATE_PATH.write_text(json.dumps(state, indent=2), encoding="utf-8")


def list_monitors() -> list:
    monitors = []
    try:
        out = subprocess.check_output(
            ["hyprctl", "monitors", "-j"], text=True, stderr=subprocess.DEVNULL, timeout=2
        )
        for m in json.loads(out):
            name = m.get("name", "")
            if name:
                monitors.append({
                    "id": name,
                    "label": f"{name} ({m.get('width', '?')}x{m.get('height', '?')})",
                })
    except Exception:
        pass
    if not monitors:
        try:
            out = subprocess.check_output(
                ["gpu-screen-recorder", "--list-monitors"],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=2,
            )
            for line in out.splitlines():
                line = line.strip()
                if line and "|" in line:
                    mon_id = line.split("|", 1)[0].strip()
                    monitors.append({"id": mon_id, "label": line})
                elif line:
                    monitors.append({"id": line, "label": line})
        except Exception:
            pass
    monitors.append({"id": "portal", "label": "Portal (Wayland Picker)"})
    monitors.append({"id": "focused", "label": "Focused Window"})
    return monitors


def list_audio_devices() -> list:
    devices = [{"id": "auto", "label": "Auto (Active Output)"}]
    try:
        out = subprocess.check_output(
            ["gpu-screen-recorder", "--list-audio-devices"],
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=2,
        )
        for line in out.splitlines():
            line = line.strip()
            if not line or "|" not in line:
                continue
            dev_id, dev_name = line.split("|", 1)
            dev_id = dev_id.strip()
            dev_name = dev_name.strip()
            if dev_id and "virt_mic" not in dev_id:
                devices.append({"id": f"device:{dev_id}", "label": dev_name or dev_id})
    except Exception:
        pass
    return devices


def list_recordings() -> list:
    ensure_dirs()
    items = []
    exts = {".mp4", ".mkv", ".webm", ".mov"}
    for p in sorted(RECORDINGS_DIR.iterdir(), key=lambda x: x.stat().st_mtime, reverse=True):
        if not p.is_file() or p.suffix.lower() not in exts:
            continue
        st = p.stat()
        size_mb = st.st_size / (1024 * 1024)
        items.append({
            "name": p.name,
            "path": str(p),
            "size_mb": round(size_mb, 2),
            "mtime": int(st.st_mtime),
            "date_str": datetime.fromtimestamp(st.st_mtime).strftime("%Y-%m-%d %H:%M"),
        })
    return items[:40]


def get_status() -> dict:
    ensure_dirs()
    st = load_state()
    pid = int(st.get("pid") or 0)
    recording = pid_alive(pid)
    if not recording and st.get("recording"):
        st["recording"] = False
        st["pid"] = 0
        save_state(st)

    started_at = float(st.get("started_at") or 0)
    elapsed_sec = max(0, int(time.time() - started_at)) if recording and started_at > 0 else 0

    return {
        "ok": True,
        "recording": recording,
        "replay_mode": bool(st.get("replay_mode", False)) if recording else False,
        "replay_sec": int(st.get("replay_sec", 0)),
        "pid": pid if recording else 0,
        "elapsed_sec": elapsed_sec,
        "output_file": st.get("output_file", ""),
        "target": st.get("target", "screen"),
        "fps": int(st.get("fps", 60)),
        "quality": st.get("quality", "very_high"),
        "codec": st.get("codec", "h264"),
        "audio": st.get("audio", "system"),
        "cursor": bool(st.get("cursor", True)),
        "recordings_dir": str(RECORDINGS_DIR),
        "monitors": list_monitors(),
        "audio_devices": list_audio_devices(),
        "recordings": list_recordings(),
    }


def pick_region() -> dict:
    try:
        out = subprocess.check_output(
            ["slurp", "-f", "%wx%h+%x+%y"], text=True, stderr=subprocess.PIPE, timeout=30
        ).strip()
        if not out:
            return {"ok": False, "error": "Selection cancelled"}
        return {"ok": True, "region": out}
    except subprocess.CalledProcessError:
        return {"ok": False, "error": "Selection cancelled"}
    except Exception as exc:
        return {"ok": False, "error": str(exc)}


def resolve_system_audio() -> str:
    """Pick the active RUNNING sink monitor (excluding virt_mic), or default_output."""
    try:
        out = subprocess.check_output(
            ["pactl", "list", "short", "sinks"], text=True, stderr=subprocess.DEVNULL, timeout=1.5
        )
        sinks = []
        for line in out.splitlines():
            parts = line.split()
            if len(parts) >= 2 and "virt_mic" not in parts[1]:
                state = parts[-1].upper()
                sinks.append((parts[1], state))
        for name, state in sinks:
            if state == "RUNNING":
                return f"device:{name}.monitor"
        cur = subprocess.check_output(
            ["pactl", "get-default-sink"], text=True, stderr=subprocess.DEVNULL, timeout=1.5
        ).strip()
        if cur and "virt_mic" in cur and sinks:
            return f"device:{sinks[0][0]}.monitor"
    except Exception:
        pass
    return "default_output"


def start_recording(payload: dict) -> dict:
    ensure_dirs()
    cur = load_state()
    if pid_alive(int(cur.get("pid") or 0)):
        return {"ok": False, "error": "Recording is already active"}

    target = str(payload.get("target") or "portal").strip()
    region = str(payload.get("region") or "").strip()
    fps = int(payload.get("fps") or 60)
    quality = str(payload.get("quality") or "very_high")
    codec = str(payload.get("codec") or "h264")
    audio = str(payload.get("audio") or "system")
    audio_device = str(payload.get("audio_device") or "auto")
    cursor = bool(payload.get("cursor", True))
    replay_sec = int(payload.get("replay_sec") or 0)

    ts = datetime.now().strftime("%Y-%m-%d_%H-%M-%S")
    out_file = RECORDINGS_DIR / f"rec-{ts}.mp4"

    cmd = ["gpu-screen-recorder"]
    if region:
        cmd += ["-w", "region", "-region", region]
    else:
        cmd += ["-w", target]

    cmd += [
        "-f", str(fps),
        "-q", quality,
        "-k", codec,
        "-cursor", "yes" if cursor else "no",
    ]

    sys_dev = audio_device if audio_device and audio_device != "auto" else resolve_system_audio()
    if audio == "system":
        cmd += ["-a", sys_dev, "-ac", "aac"]
    elif audio == "mic":
        cmd += ["-a", "default_input", "-ac", "aac"]
    elif audio == "both":
        cmd += ["-a", f"{sys_dev}|default_input", "-ac", "aac"]

    if replay_sec > 0:
        cmd += ["-c", "mp4", "-r", str(replay_sec), "-o", str(RECORDINGS_DIR)]
    else:
        cmd += ["-c", "mp4", "-o", str(out_file)]

    log_path = STATE_PATH.parent / "tyme-recorder.log"
    with open(log_path, "wb") as logf:
        proc = subprocess.Popen(
            cmd,
            stdout=logf,
            stderr=logf,
            stdin=subprocess.DEVNULL,
            start_new_session=True,
        )

    time.sleep(0.35)
    if proc.poll() is not None:
        err = ""
        try:
            lines = [ln.strip() for ln in log_path.read_text(encoding="utf-8", errors="ignore").splitlines() if ln.strip()]
            gsr_errs = [ln for ln in lines if "error" in ln.lower()]
            err = gsr_errs[0] if gsr_errs else (lines[0] if lines else "")
        except Exception:
            err = f"Exited with code {proc.returncode}"
        return {"ok": False, "error": err or "Failed to start gpu-screen-recorder"}

    save_state({
        "recording": True,
        "replay_mode": replay_sec > 0,
        "replay_sec": replay_sec,
        "pid": proc.pid,
        "started_at": time.time(),
        "output_file": str(RECORDINGS_DIR if replay_sec > 0 else out_file),
        "target": region if region else target,
        "fps": fps,
        "quality": quality,
        "codec": codec,
        "audio": audio,
        "cursor": cursor,
    })
    return get_status()


def stop_recording() -> dict:
    st = load_state()
    pid = int(st.get("pid") or 0)
    if pid_alive(pid):
        try:
            os.kill(pid, signal.SIGINT)
            for _ in range(30):
                if not pid_alive(pid):
                    break
                time.sleep(0.1)
            if pid_alive(pid):
                os.kill(pid, signal.SIGTERM)
        except OSError:
            pass
    st["recording"] = False
    st["pid"] = 0
    save_state(st)
    return get_status()


def notify(title: str, body: str = "") -> None:
    try:
        subprocess.Popen(
            ["notify-send", "-a", "Tyme Recorder", title, body],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        pass


def default_monitor_target() -> str:
    try:
        out = subprocess.check_output(
            ["hyprctl", "monitors", "-j"], text=True, stderr=subprocess.DEVNULL, timeout=2
        )
        mons = json.loads(out)
        for m in mons:
            if m.get("focused") and m.get("name"):
                return m["name"]
        if mons and mons[0].get("name"):
            return mons[0]["name"]
    except Exception:
        pass
    return "screen"


def clip_60(replay_sec: int = 60, notify_user: bool = True) -> dict:
    st = load_state()
    pid = int(st.get("pid") or 0)
    if pid_alive(pid) and st.get("replay_mode"):
        try:
            os.kill(pid, signal.SIGUSR1)
            if notify_user:
                notify("Clip Saved", f"Saved last {st.get('replay_sec', replay_sec)}s to ~/Videos/Recordings")
            return {"ok": True, "action": "saved", "replay_sec": st.get("replay_sec", replay_sec)}
        except OSError as exc:
            if notify_user:
                notify("Clip Failed", str(exc))
            return {"ok": False, "error": str(exc)}

    if pid_alive(pid):
        if notify_user:
            notify("Recorder Busy", "A regular recording is currently active")
        return {"ok": False, "error": "A regular recording is currently active"}

    res = start_recording({
        "target": default_monitor_target(),
        "fps": 60,
        "quality": "very_high",
        "codec": "h264",
        "audio": "system",
        "cursor": True,
        "replay_sec": replay_sec,
    })
    if res.get("ok") and notify_user:
        notify("Clipper Ready", f"{replay_sec}s replay buffer started — press Super+Delete to save a clip")
    elif not res.get("ok") and notify_user:
        notify("Clipper Error", res.get("error", "Failed to start replay buffer"))
    return res


def save_replay() -> dict:
    st = load_state()
    pid = int(st.get("pid") or 0)
    if not pid_alive(pid):
        return {"ok": False, "error": "Replay buffer is not running"}
    try:
        os.kill(pid, signal.SIGUSR1)
        return {"ok": True, "message": "Replay saved"}
    except OSError as exc:
        return {"ok": False, "error": str(exc)}


def delete_recording(path_str: str) -> dict:
    try:
        target = Path(path_str).resolve()
        rec_dir = RECORDINGS_DIR.resolve()
        if rec_dir not in target.parents or not target.is_file():
            return {"ok": False, "error": "Invalid recording path"}
        target.unlink()
        return get_status()
    except Exception as exc:
        return {"ok": False, "error": str(exc)}


def main() -> None:
    args = sys.argv[1:]
    cmd = args[0] if args else "status"

    if cmd == "status":
        res = get_status()
    elif cmd == "pick-region":
        res = pick_region()
    elif cmd == "start":
        payload = json.loads(args[1]) if len(args) > 1 else {}
        res = start_recording(payload)
    elif cmd == "stop":
        res = stop_recording()
    elif cmd == "save-replay":
        res = save_replay()
    elif cmd == "clip":
        sec = int(args[1]) if len(args) > 1 else 60
        res = clip_60(sec, notify_user=True)
    elif cmd == "ensure-replay":
        sec = int(args[1]) if len(args) > 1 else 60
        st = load_state()
        if pid_alive(int(st.get("pid") or 0)):
            res = get_status()
        else:
            res = clip_60(sec, notify_user=False)
    elif cmd == "delete":
        res = delete_recording(args[1] if len(args) > 1 else "")
    else:
        res = {"ok": False, "error": f"Unknown command: {cmd}"}

    print(json.dumps(res))


if __name__ == "__main__":
    main()
