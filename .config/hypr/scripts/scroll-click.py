#!/usr/bin/env python3
import fcntl
import os
import selectors
import sys
import time
import evdev
from evdev import ecodes

VIRTUAL_NAME = "scroll-click-virtual-mouse"
RUNTIME_DIR = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
DISABLE_FILE = os.path.join(RUNTIME_DIR, "scroll-click.disabled")
LOCK_FILE = os.path.join(RUNTIME_DIR, "scroll-click.lock")


def is_enabled():
    return not os.path.exists(DISABLE_FILE)


def is_target_mouse(dev):
    if dev.name == VIRTUAL_NAME:
        return False
    caps = dev.capabilities()
    keys = caps.get(ecodes.EV_KEY, [])
    rels = caps.get(ecodes.EV_REL, [])
    return ecodes.BTN_EXTRA in keys and (
        ecodes.REL_WHEEL in rels or ecodes.REL_WHEEL_HI_RES in rels
    )


def make_uinput(dev):
    caps = {}
    for ev_type, codes in dev.capabilities().items():
        if ev_type == ecodes.EV_SYN:
            continue
        caps[ev_type] = codes
    return evdev.UInput(caps, name=VIRTUAL_NAME)


def emit_click(ui, button):
    ui.write(ecodes.EV_KEY, button, 1)
    ui.syn()
    ui.write(ecodes.EV_KEY, button, 0)
    ui.syn()


class DeviceState:
    def __init__(self, dev, ui):
        self.dev = dev
        self.ui = ui
        self.mouse5_held = False
        self.used_for_scroll = False

    def close(self):
        try:
            self.dev.ungrab()
        except OSError:
            pass
        try:
            self.dev.close()
        except OSError:
            pass
        try:
            self.ui.close()
        except OSError:
            pass


def scan_devices(sel, active_paths):
    for path in evdev.list_devices():
        if path in active_paths:
            continue
        try:
            dev = evdev.InputDevice(path)
            if not is_target_mouse(dev):
                dev.close()
                continue
            dev.grab()
            ui = make_uinput(dev)
            state = DeviceState(dev, ui)
            sel.register(dev, selectors.EVENT_READ, state)
            active_paths[path] = state
        except OSError:
            pass


def handle_event(state, ev):
    if ev.type == ecodes.EV_KEY and ev.code == ecodes.BTN_EXTRA:
        if ev.value == 1:
            if is_enabled():
                state.mouse5_held = True
                state.used_for_scroll = False
                return
        elif ev.value == 0:
            if state.mouse5_held:
                state.mouse5_held = False
                if not state.used_for_scroll:
                    emit_click(state.ui, ecodes.BTN_EXTRA)
                return
        elif ev.value == 2 and state.mouse5_held:
            return

    if state.mouse5_held and ev.type == ecodes.EV_REL:
        if ev.code == ecodes.REL_WHEEL:
            state.used_for_scroll = True
            if ev.value > 0:
                emit_click(state.ui, ecodes.BTN_RIGHT)
            elif ev.value < 0:
                emit_click(state.ui, ecodes.BTN_LEFT)
            return
        if ev.code == ecodes.REL_WHEEL_HI_RES:
            state.used_for_scroll = True
            return

    state.ui.write_event(ev)


def main():
    lock_fd = open(LOCK_FILE, "w")
    try:
        fcntl.flock(lock_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit(0)

    sel = selectors.DefaultSelector()
    active_paths = {}
    last_scan = 0.0

    try:
        while True:
            now = time.monotonic()
            if now - last_scan >= 3.0:
                scan_devices(sel, active_paths)
                last_scan = now

            events = sel.select(timeout=3.0)
            for key, _ in events:
                state = key.data
                try:
                    for ev in state.dev.read():
                        handle_event(state, ev)
                except OSError:
                    sel.unregister(state.dev)
                    active_paths.pop(state.dev.path, None)
                    state.close()
    finally:
        for state in list(active_paths.values()):
            state.close()
        sel.close()


if __name__ == "__main__":
    main()
