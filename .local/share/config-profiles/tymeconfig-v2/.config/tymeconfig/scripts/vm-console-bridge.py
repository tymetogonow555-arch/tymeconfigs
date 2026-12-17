#!/usr/bin/env python3
"""
Inline QEMU QMP console bridge for VMsCard.qml:
  - Streams QMP screendump PPM frames into alternating /dev/shm slots (zero conversion overhead).
  - Reads JSON input events from stdin and forwards to QMP input-send-event (usb-tablet abs mouse + QKeyCode keys).
"""

from __future__ import annotations

import json
import os
import socket
import sys
import threading
import time
from pathlib import Path

QMP_SOCK = sys.argv[1]
VM_ID = sys.argv[2]
SHM_PREFIX = f"/dev/shm/tyme-vm-{VM_ID}"

stop_event = threading.Event()
qmp_lock = threading.Lock()
state = {"interval": 0.12}  # default ~8 FPS preview; boosted to ~25 FPS while controlling


def read_ppm_dims(path: str) -> tuple[int, int]:
    with open(path, "rb") as f:
        header = f.read(128)
    tokens: list[bytes] = []
    i = 0
    n = len(header)
    while i < n and len(tokens) < 4:
        if header[i] in (32, 9, 10, 13):
            i += 1
            continue
        if header[i] == 35:  # '#' comment
            while i < n and header[i] != 10:
                i += 1
            continue
        j = i
        while j < n and header[j] not in (32, 9, 10, 13):
            j += 1
        tokens.append(header[i:j])
        i = j
    if len(tokens) >= 3 and tokens[0] == b"P6":
        return int(tokens[1]), int(tokens[2])
    return 0, 0


class QmpClient:
    def __init__(self, sock_path: str) -> None:
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(3.0)
        self.sock.connect(sock_path)
        self._buf = b""
        self._read_line()  # greeting
        self.cmd("qmp_capabilities")

    def _read_line(self) -> dict:
        while b"\n" not in self._buf:
            chunk = self.sock.recv(4096)
            if not chunk:
                raise EOFError("QMP closed")
            self._buf += chunk
        idx = self._buf.index(b"\n")
        line = self._buf[:idx].decode(errors="ignore").strip()
        self._buf = self._buf[idx + 1 :]
        return json.loads(line) if line else {}

    def cmd(self, execute: str, arguments: dict | None = None) -> dict:
        payload: dict = {"execute": execute}
        if arguments is not None:
            payload["arguments"] = arguments
        with qmp_lock:
            self.sock.sendall((json.dumps(payload) + "\n").encode())
            while True:
                msg = self._read_line()
                if "return" in msg or "error" in msg:
                    return msg

    def close(self) -> None:
        try:
            self.sock.close()
        except Exception:
            pass


def stdin_reader(qmp: QmpClient) -> None:
    for line in sys.stdin:
        if stop_event.is_set():
            break
        raw = line.strip()
        if not raw:
            continue
        try:
            ev = json.loads(raw)
        except Exception:
            continue

        etype = ev.get("type")
        try:
            if etype == "rate":
                fps = max(2, min(30, int(ev.get("fps", 8))))
                state["interval"] = 1.0 / fps
            elif etype == "mouse_move":
                x = max(0, min(32767, int(ev.get("x", 0))))
                y = max(0, min(32767, int(ev.get("y", 0))))
                qmp.cmd("input-send-event", {
                    "events": [
                        {"type": "abs", "data": {"axis": "x", "value": x}},
                        {"type": "abs", "data": {"axis": "y", "value": y}},
                    ]
                })
            elif etype == "mouse_btn":
                events = []
                if "x" in ev and "y" in ev:
                    x = max(0, min(32767, int(ev["x"])))
                    y = max(0, min(32767, int(ev["y"])))
                    events.append({"type": "abs", "data": {"axis": "x", "value": x}})
                    events.append({"type": "abs", "data": {"axis": "y", "value": y}})
                events.append({
                    "type": "btn",
                    "data": {"button": str(ev.get("btn", "left")), "down": bool(ev.get("down", True))},
                })
                qmp.cmd("input-send-event", {"events": events})
            elif etype == "key":
                qcode = str(ev.get("qcode", ""))
                if qcode:
                    qmp.cmd("input-send-event", {
                        "events": [{
                            "type": "key",
                            "data": {"down": bool(ev.get("down", True)), "key": {"type": "qcode", "data": qcode}},
                        }]
                    })
            elif etype == "cad":
                for down in (True, False):
                    qmp.cmd("input-send-event", {
                        "events": [
                            {"type": "key", "data": {"down": down, "key": {"type": "qcode", "data": "ctrl"}}},
                            {"type": "key", "data": {"down": down, "key": {"type": "qcode", "data": "alt"}}},
                            {"type": "key", "data": {"down": down, "key": {"type": "qcode", "data": "delete"}}},
                        ]
                    })
        except Exception:
            break
    stop_event.set()


def main() -> None:
    try:
        qmp = QmpClient(QMP_SOCK)
    except Exception as exc:
        sys.stdout.write(json.dumps({"error": str(exc)}) + "\n")
        sys.stdout.flush()
        return

    t = threading.Thread(target=stdin_reader, args=(qmp,), daemon=True)
    t.start()

    slot = 0
    try:
        while not stop_event.is_set():
            t0 = time.perf_counter()
            out_path = f"{SHM_PREFIX}-{slot}.ppm"
            slot = 1 - slot
            res = qmp.cmd("screendump", {"filename": out_path})
            if "error" in res:
                time.sleep(0.2)
                continue
            w, h = read_ppm_dims(out_path)
            if w > 0 and h > 0:
                sys.stdout.write(json.dumps({"w": w, "h": h, "path": out_path}) + "\n")
                sys.stdout.flush()
            dt = time.perf_counter() - t0
            rem = state["interval"] - dt
            if rem > 0.002:
                time.sleep(rem)
    except Exception:
        pass
    finally:
        stop_event.set()
        qmp.close()
        for s in (0, 1):
            p = Path(f"{SHM_PREFIX}-{s}.ppm")
            if p.exists():
                try:
                    p.unlink()
                except Exception:
                    pass


if __name__ == "__main__":
    main()
