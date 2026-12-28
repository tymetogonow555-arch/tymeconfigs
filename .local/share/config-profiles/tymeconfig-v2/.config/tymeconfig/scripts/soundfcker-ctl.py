#!/usr/bin/env python3
"""Control CLI for soundf**ker daemon."""

import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import time

UID = os.getuid()
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{UID}"))
SOCK_PATH = RUNTIME / "soundfcker.sock"
STATE_PATH = RUNTIME / "soundfcker-state.json"
DAEMON_PATH = Path(__file__).resolve().with_name("soundfcker-daemon.py")
SOUNDS_DIR = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share")) / "soundfcker" / "sounds"


def is_running() -> bool:
    if not SOCK_PATH.exists():
        return False
    res = subprocess.run(["pgrep", "-f", r"python3? .*soundfcker-daemon\.py$"], capture_output=True, check=False)
    return res.returncode == 0


def ensure_daemon() -> None:
    if is_running():
        return
    subprocess.Popen(
        [sys.executable, str(DAEMON_PATH)],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        stdin=subprocess.DEVNULL,
        start_new_session=True,
    )
    for _ in range(30):
        if SOCK_PATH.exists() and STATE_PATH.exists():
            return
        time.sleep(0.1)


def send_json(payload: dict) -> None:
    data = json.dumps(payload).encode("utf-8")
    if SOCK_PATH.exists():
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as s:
                s.sendto(data, str(SOCK_PATH))
            return
        except OSError:
            pass
    ensure_daemon()
    with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as s:
        s.sendto(data, str(SOCK_PATH))


def import_sounds() -> None:
    SOUNDS_DIR.mkdir(parents=True, exist_ok=True)
    res = subprocess.run(
        [
            "zenity", "--file-selection", "--multiple", "--separator=|",
            "--title=Add Sounds to soundf**ker",
            "--file-filter=Audio files | *.wav *.mp3 *.ogg *.flac *.m4a *.opus *.webm *.aac",
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if res.returncode != 0 or not res.stdout.strip():
        return
    for raw in res.stdout.strip().split("|"):
        src = Path(raw.strip())
        if src.is_file():
            dst = SOUNDS_DIR / src.name
            if dst.exists() and dst != src:
                dst = SOUNDS_DIR / f"{src.stem}_{int(time.time())}{src.suffix}"
            shutil.copy2(src, dst)
    send_json({"op": "refresh"})


def main() -> int:
    if len(sys.argv) < 2:
        ensure_daemon()
        return 0
    sub = sys.argv[1]
    if sub == "ensure":
        ensure_daemon()
    elif sub == "cmd" and len(sys.argv) >= 3:
        send_json(json.loads(sys.argv[2]))
    elif sub == "import":
        import_sounds()
    elif sub == "browse":
        target = Path(sys.argv[2]).expanduser() if len(sys.argv) >= 3 and sys.argv[2] else Path.home()
        if not target.is_dir():
            target = Path.home()
        target = target.resolve()
        exts = {".wav", ".mp3", ".ogg", ".flac", ".m4a", ".opus", ".webm", ".aac"}
        dirs = []
        files = []
        try:
            for entry in sorted(target.iterdir(), key=lambda x: x.name.lower()):
                if entry.name.startswith("."):
                    continue
                if entry.is_dir():
                    dirs.append({"name": entry.name, "path": str(entry)})
                elif entry.is_file() and entry.suffix.lower() in exts:
                    files.append({"name": entry.name, "path": str(entry), "size": entry.stat().st_size})
        except PermissionError:
            pass
        print(json.dumps({
            "path": str(target),
            "parent": str(target.parent) if target.parent != target else "",
            "home": str(Path.home()),
            "dirs": dirs,
            "files": files,
        }))
    elif sub == "import-paths" and len(sys.argv) >= 3:
        SOUNDS_DIR.mkdir(parents=True, exist_ok=True)
        paths = json.loads(sys.argv[2])
        for raw in paths:
            src = Path(raw)
            if src.is_file():
                dst = SOUNDS_DIR / src.name
                if dst.exists() and dst != src:
                    dst = SOUNDS_DIR / f"{src.stem}_{int(time.time())}{src.suffix}"
                shutil.copy2(src, dst)
        send_json({"op": "refresh"})
    elif sub == "open-folder":
        SOUNDS_DIR.mkdir(parents=True, exist_ok=True)
        subprocess.Popen(["xdg-open", str(SOUNDS_DIR)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    elif sub == "stop":
        send_json({"op": "stop_all"})
    elif sub == "play" and len(sys.argv) >= 3:
        send_json({"op": "play", "path": sys.argv[2]})
    elif sub == "speak" and len(sys.argv) >= 3:
        send_json({"op": "speak", "text": " ".join(sys.argv[2:])})
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
