#!/usr/bin/env python3
"""soundf**ker: real-time virtual-mic DSP, voice changer, loudmic, dogshit micer, and soundboard daemon."""

from collections import deque
import ctypes
import fcntl
import json
import math
import os
from pathlib import Path
import socket
import subprocess
import sys
import threading
import time
import wave

import numpy as np
from scipy import signal

SR = 48000
BLOCK = 128  # ~2.67 ms
os.environ.setdefault("PULSE_LATENCY_MSEC", "5")
UID = os.getuid()
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{UID}"))
SOCK_PATH = RUNTIME / "soundfcker.sock"
LOCK_PATH = RUNTIME / "soundfcker.lock"
STATE_PATH = RUNTIME / "soundfcker-state.json"
METER_PATH = RUNTIME / "soundfcker-meter.json"

DATA_DIR = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share")) / "soundfcker"
SOUNDS_DIR = DATA_DIR / "sounds"
CONFIG_PATH = DATA_DIR / "config.json"

AUDIO_EXTS = {".wav", ".mp3", ".ogg", ".flac", ".m4a", ".opus", ".webm", ".aac"}

PA_STREAM_PLAYBACK = 1
PA_STREAM_RECORD = 2
PA_SAMPLE_FLOAT32LE = 5

PA_CONTEXT_READY = 4
PA_CONTEXT_FAILED = 5
PA_CONTEXT_TERMINATED = 6

PA_STREAM_READY = 2
PA_STREAM_FAILED = 3
PA_STREAM_TERMINATED = 4

PA_SEEK_RELATIVE = 0
PA_STREAM_ADJUST_LATENCY = 0x2000


class PA_SampleSpec(ctypes.Structure):
    _fields_ = [("format", ctypes.c_int), ("rate", ctypes.c_uint32), ("channels", ctypes.c_uint8)]


class PA_BufferAttr(ctypes.Structure):
    _fields_ = [
        ("maxlength", ctypes.c_uint32),
        ("tlength", ctypes.c_uint32),
        ("prebuf", ctypes.c_uint32),
        ("minreq", ctypes.c_uint32),
        ("fragsize", ctypes.c_uint32),
    ]


_lp = ctypes.CDLL("libpulse.so.0")
_CTX_CB = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.c_void_p)
_STR_CB = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.c_void_p)
_REQ_CB = ctypes.CFUNCTYPE(None, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p)

_lp.pa_threaded_mainloop_new.restype = ctypes.c_void_p
_lp.pa_threaded_mainloop_free.argtypes = [ctypes.c_void_p]
_lp.pa_threaded_mainloop_start.restype = ctypes.c_int
_lp.pa_threaded_mainloop_start.argtypes = [ctypes.c_void_p]
_lp.pa_threaded_mainloop_stop.argtypes = [ctypes.c_void_p]
_lp.pa_threaded_mainloop_lock.argtypes = [ctypes.c_void_p]
_lp.pa_threaded_mainloop_unlock.argtypes = [ctypes.c_void_p]
_lp.pa_threaded_mainloop_wait.argtypes = [ctypes.c_void_p]
_lp.pa_threaded_mainloop_signal.argtypes = [ctypes.c_void_p, ctypes.c_int]
_lp.pa_threaded_mainloop_get_api.restype = ctypes.c_void_p
_lp.pa_threaded_mainloop_get_api.argtypes = [ctypes.c_void_p]

_lp.pa_context_new.restype = ctypes.c_void_p
_lp.pa_context_new.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
_lp.pa_context_unref.argtypes = [ctypes.c_void_p]
_lp.pa_context_set_state_callback.argtypes = [ctypes.c_void_p, _CTX_CB, ctypes.c_void_p]
_lp.pa_context_connect.restype = ctypes.c_int
_lp.pa_context_connect.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int, ctypes.c_void_p]
_lp.pa_context_disconnect.argtypes = [ctypes.c_void_p]
_lp.pa_context_get_state.restype = ctypes.c_int
_lp.pa_context_get_state.argtypes = [ctypes.c_void_p]

_lp.pa_stream_new.restype = ctypes.c_void_p
_lp.pa_stream_new.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.POINTER(PA_SampleSpec), ctypes.c_void_p]
_lp.pa_stream_unref.argtypes = [ctypes.c_void_p]
_lp.pa_stream_get_state.restype = ctypes.c_int
_lp.pa_stream_get_state.argtypes = [ctypes.c_void_p]
_lp.pa_stream_set_state_callback.argtypes = [ctypes.c_void_p, _STR_CB, ctypes.c_void_p]
_lp.pa_stream_set_read_callback.argtypes = [ctypes.c_void_p, _REQ_CB, ctypes.c_void_p]
_lp.pa_stream_connect_playback.restype = ctypes.c_int
_lp.pa_stream_connect_playback.argtypes = [
    ctypes.c_void_p, ctypes.c_char_p, ctypes.POINTER(PA_BufferAttr), ctypes.c_int, ctypes.c_void_p, ctypes.c_void_p,
]
_lp.pa_stream_connect_record.restype = ctypes.c_int
_lp.pa_stream_connect_record.argtypes = [
    ctypes.c_void_p, ctypes.c_char_p, ctypes.POINTER(PA_BufferAttr), ctypes.c_int,
]
_lp.pa_stream_disconnect.restype = ctypes.c_int
_lp.pa_stream_disconnect.argtypes = [ctypes.c_void_p]
_lp.pa_stream_write.restype = ctypes.c_int
_lp.pa_stream_write.argtypes = [
    ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_int64, ctypes.c_int,
]
_lp.pa_stream_peek.restype = ctypes.c_int
_lp.pa_stream_peek.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p), ctypes.POINTER(ctypes.c_size_t)]
_lp.pa_stream_drop.restype = ctypes.c_int
_lp.pa_stream_drop.argtypes = [ctypes.c_void_p]
_lp.pa_stream_writable_size.restype = ctypes.c_size_t
_lp.pa_stream_writable_size.argtypes = [ctypes.c_void_p]
_lp.pa_stream_readable_size.restype = ctypes.c_size_t
_lp.pa_stream_readable_size.argtypes = [ctypes.c_void_p]
_lp.pa_stream_flush.restype = ctypes.c_void_p
_lp.pa_stream_flush.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p]
_lp.pa_operation_unref.argtypes = [ctypes.c_void_p]


class PulseClient:
    """Async libpulse client with PA_STREAM_ADJUST_LATENCY for true low-latency I/O."""

    def __init__(self, app_name: bytes = b"soundfcker") -> None:
        self.ml = _lp.pa_threaded_mainloop_new()
        self.api = _lp.pa_threaded_mainloop_get_api(self.ml)
        self.ctx = _lp.pa_context_new(self.api, app_name)
        self._in_buf = bytearray()

        @_CTX_CB
        def _on_ctx(_c, _ud):
            _lp.pa_threaded_mainloop_signal(self.ml, 0)

        @_STR_CB
        def _on_str(_s, _ud):
            _lp.pa_threaded_mainloop_signal(self.ml, 0)

        @_REQ_CB
        def _on_read(_s, _nbytes, _ud):
            _lp.pa_threaded_mainloop_signal(self.ml, 0)

        self._cb_ctx = _on_ctx
        self._cb_str = _on_str
        self._cb_read = _on_read

        _lp.pa_context_set_state_callback(self.ctx, self._cb_ctx, None)
        _lp.pa_threaded_mainloop_lock(self.ml)
        _lp.pa_threaded_mainloop_start(self.ml)
        _lp.pa_context_connect(self.ctx, None, 0, None)
        while True:
            st = _lp.pa_context_get_state(self.ctx)
            if st == PA_CONTEXT_READY:
                break
            if st in (PA_CONTEXT_FAILED, PA_CONTEXT_TERMINATED):
                _lp.pa_threaded_mainloop_unlock(self.ml)
                raise RuntimeError("PulseAudio context connection failed")
            _lp.pa_threaded_mainloop_wait(self.ml)
        _lp.pa_threaded_mainloop_unlock(self.ml)

    def open_playback(self, name: bytes, dev: bytes | None, channels: int, battr: PA_BufferAttr) -> ctypes.c_void_p | None:
        spec = PA_SampleSpec(PA_SAMPLE_FLOAT32LE, SR, channels)
        _lp.pa_threaded_mainloop_lock(self.ml)
        s = _lp.pa_stream_new(self.ctx, name, ctypes.byref(spec), None)
        if not s:
            _lp.pa_threaded_mainloop_unlock(self.ml)
            return None
        _lp.pa_stream_set_state_callback(s, self._cb_str, None)
        rc = _lp.pa_stream_connect_playback(s, dev, ctypes.byref(battr), PA_STREAM_ADJUST_LATENCY, None, None)
        if rc < 0:
            _lp.pa_stream_unref(s)
            _lp.pa_threaded_mainloop_unlock(self.ml)
            return None
        while True:
            st = _lp.pa_stream_get_state(s)
            if st == PA_STREAM_READY:
                break
            if st in (PA_STREAM_FAILED, PA_STREAM_TERMINATED):
                _lp.pa_stream_disconnect(s)
                _lp.pa_stream_unref(s)
                _lp.pa_threaded_mainloop_unlock(self.ml)
                return None
            _lp.pa_threaded_mainloop_wait(self.ml)
        _lp.pa_threaded_mainloop_unlock(self.ml)
        return s

    def open_record(self, name: bytes, dev: bytes | None, channels: int, battr: PA_BufferAttr) -> ctypes.c_void_p | None:
        spec = PA_SampleSpec(PA_SAMPLE_FLOAT32LE, SR, channels)
        _lp.pa_threaded_mainloop_lock(self.ml)
        self._in_buf.clear()
        s = _lp.pa_stream_new(self.ctx, name, ctypes.byref(spec), None)
        if not s:
            _lp.pa_threaded_mainloop_unlock(self.ml)
            return None
        _lp.pa_stream_set_state_callback(s, self._cb_str, None)
        _lp.pa_stream_set_read_callback(s, self._cb_read, None)
        rc = _lp.pa_stream_connect_record(s, dev, ctypes.byref(battr), PA_STREAM_ADJUST_LATENCY)
        if rc < 0:
            _lp.pa_stream_unref(s)
            _lp.pa_threaded_mainloop_unlock(self.ml)
            return None
        while True:
            st = _lp.pa_stream_get_state(s)
            if st == PA_STREAM_READY:
                break
            if st in (PA_STREAM_FAILED, PA_STREAM_TERMINATED):
                _lp.pa_stream_disconnect(s)
                _lp.pa_stream_unref(s)
                _lp.pa_threaded_mainloop_unlock(self.ml)
                return None
            _lp.pa_threaded_mainloop_wait(self.ml)
        _lp.pa_threaded_mainloop_unlock(self.ml)
        return s

    def close_stream(self, s: ctypes.c_void_p | None) -> None:
        if not s:
            return
        _lp.pa_threaded_mainloop_lock(self.ml)
        _lp.pa_stream_set_state_callback(s, _STR_CB(), None)
        _lp.pa_stream_set_read_callback(s, _REQ_CB(), None)
        _lp.pa_stream_disconnect(s)
        _lp.pa_stream_unref(s)
        _lp.pa_threaded_mainloop_unlock(self.ml)

    def read_block(self, s: ctypes.c_void_p, nbytes: int, out_arr: np.ndarray) -> bool:
        _lp.pa_threaded_mainloop_lock(self.ml)
        try:
            while len(self._in_buf) < nbytes:
                if _lp.pa_stream_get_state(s) != PA_STREAM_READY:
                    return False
                while _lp.pa_stream_readable_size(s) > 0:
                    data_ptr = ctypes.c_void_p()
                    frag_len = ctypes.c_size_t(0)
                    if _lp.pa_stream_peek(s, ctypes.byref(data_ptr), ctypes.byref(frag_len)) < 0:
                        return False
                    if frag_len.value == 0:
                        break
                    if data_ptr.value:
                        self._in_buf.extend(ctypes.string_at(data_ptr.value, frag_len.value))
                    else:
                        self._in_buf.extend(b"\x00" * frag_len.value)
                    _lp.pa_stream_drop(s)
                if len(self._in_buf) >= nbytes:
                    break
                _lp.pa_threaded_mainloop_wait(self.ml)
            # Never let stale mic audio queue up
            if len(self._in_buf) > nbytes * 3:
                del self._in_buf[:-nbytes]
            ctypes.memmove(out_arr.ctypes.data, bytes(self._in_buf[:nbytes]), nbytes)
            del self._in_buf[:nbytes]
            return True
        finally:
            _lp.pa_threaded_mainloop_unlock(self.ml)

    def write_nonblock(self, s: ctypes.c_void_p, arr: np.ndarray) -> bool:
        nbytes = arr.nbytes
        _lp.pa_threaded_mainloop_lock(self.ml)
        try:
            if _lp.pa_stream_get_state(s) != PA_STREAM_READY:
                return False
            avail = _lp.pa_stream_writable_size(s)
            if avail < nbytes:
                return True
            rc = _lp.pa_stream_write(s, arr.ctypes.data, nbytes, None, 0, PA_SEEK_RELATIVE)
            return rc >= 0
        finally:
            _lp.pa_threaded_mainloop_unlock(self.ml)

    def flush_stream(self, s: ctypes.c_void_p | None) -> None:
        if not s:
            return
        _lp.pa_threaded_mainloop_lock(self.ml)
        try:
            if _lp.pa_stream_get_state(s) == PA_STREAM_READY:
                op = _lp.pa_stream_flush(s, None, None)
                if op:
                    _lp.pa_operation_unref(op)
        finally:
            _lp.pa_threaded_mainloop_unlock(self.ml)


DEFAULT_CONFIG = {
    "enabled": True,
    "mic_passthrough": True,
    "monitor_enabled": False,
    "monitor_volume": 0.35,
    "input_source": "",
    "mic_gain": 1.0,          # 0.0 .. 50.0 (no-limit up to 5000%+)
    "loudmic": False,
    "clip_mode": "hard",      # "hard" | "soft"
    "dogshit_enabled": False,
    "dogshit_amount": 0.75,   # 0.0 .. 1.0
    "voice_preset": "normal", # normal, deep, chipmunk, demon, robot, radio, megaphone, alien
    "pitch_semitones": 0.0,   # -12.0 .. +12.0
    "fx_bass": 0.0,           # 0.0 .. 1.0
    "fx_echo": 0.0,           # 0.0 .. 1.0
    "fx_reverb": 0.0,         # 0.0 .. 1.0
    "fx_bitcrush": 0.0,       # 0.0 .. 1.0
    "fx_ringmod": 0.0,        # 0.0 .. 1.0
    "noise_gate": 0.0,        # 0.0 .. 1.0
    "sb_volume": 1.0,         # 0.0 .. 50.0
    "sb_speed": 1.0,          # 0.25 .. 2.5
    "sb_overlap": True,
    "sb_loop": False,
    "tts_voice": "normal",
}

# (espeak_voice, pitch_0_99, speed_wpm, amp_0_200, dsp_fx)
TTS_VOICES: dict[str, tuple[str, int, int, int, str]] = {
    "normal": ("en-us", 50, 175, 100, "none"),
    "screaming": ("en-us+m3", 82, 220, 200, "scream"),
    "ai_ahh": ("en-us+klatt4", 42, 168, 120, "ai_ahh"),
    "demon": ("en-us+Demonic", 10, 132, 160, "demon"),
    "chipmunk": ("en-us+f4", 96, 230, 120, "bright"),
    "xbox_mic": ("en-us+m7", 54, 192, 190, "xbox"),
    "announcer": ("en-us+announcer", 18, 145, 140, "hall"),
    "anxious": ("en-us+AnxiousAndy", 70, 240, 130, "tremolo"),
    "grandpa": ("en-us+grandpa", 28, 122, 115, "tremolo"),
    "whisper": ("en-us+whisper", 36, 142, 145, "whisper"),
    "robot": ("en-us+UniRobot", 45, 155, 130, "robot"),
    "british": ("en-gb+Mr serious", 44, 160, 110, "none"),
    "scottish": ("en-gb-scotland+m4", 36, 188, 150, "drive"),
    "croak": ("en-us+croak", 30, 150, 135, "drive"),
    "girl": ("en-us+f2", 84, 178, 110, "bright"),
}

_CHAOS_VARIANTS = [
    "en-us+m3", "en-us+klatt4", "en-us+Demonic", "en-us+f4", "en-us+AnxiousAndy",
    "en-us+UniRobot", "en-us+croak", "en-us+whisper", "en-gb-scotland+m4", "en-us+announcer",
    "en-us+grandpa", "en-us+robosoft", "en-us+Tweaky", "en-us+Storm",
]


def pactl(*args: str) -> str:
    res = subprocess.run(["pactl", *args], capture_output=True, text=True, check=False)
    return res.stdout.strip()


def ensure_virtual_mic() -> None:
    sinks = pactl("list", "short", "sinks")
    if "virt_mic\t" not in sinks:
        pactl(
            "load-module", "module-null-sink",
            "sink_name=virt_mic", "sink_properties=device.description=virt_mic",
        )
    sources = pactl("list", "short", "sources")
    if "virt_mic_mic\t" not in sources:
        pactl(
            "load-module", "module-remap-source",
            "master=virt_mic.monitor", "source_name=virt_mic_mic",
            "source_properties=device.description=virt_mic_mic",
        )


def list_hw_sources() -> list[dict]:
    raw = pactl("-f", "json", "list", "sources")
    try:
        items = json.loads(raw)
    except Exception:
        return []
    out = []
    for s in items:
        name = s.get("name", "")
        if not name or name == "virt_mic_mic" or ".monitor" in name:
            continue
        out.append({
            "name": name,
            "description": s.get("description") or name,
        })
    return out


def pick_hw_source(preferred: str = "") -> str:
    sources = list_hw_sources()
    if not sources:
        return ""
    if preferred:
        for s in sources:
            if s["name"] == preferred:
                return preferred
    default_src = pactl("get-default-source")
    if default_src and default_src != "virt_mic_mic" and ".monitor" not in default_src:
        for s in sources:
            if s["name"] == default_src:
                return default_src
    return sources[0]["name"]


def _write_wav(path: Path, data: np.ndarray) -> None:
    pcm = np.clip(data, -1.0, 1.0)
    pcm_i16 = (pcm * 32767.0).astype(np.int16)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm_i16.tobytes())


def generate_starter_sounds() -> None:
    if SOUNDS_DIR.exists():
        return
    SOUNDS_DIR.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(42)

    # 1. Vine Boom
    t = np.linspace(0, 1.1, int(SR * 1.1), endpoint=False)
    f_boom = 120.0 * np.exp(-6.5 * t) + 34.0
    phase = 2 * np.pi * np.cumsum(f_boom) / SR
    boom = np.tanh(2.5 * np.sin(phase) * np.exp(-2.8 * t)) + 0.15 * rng.standard_normal(len(t)) * np.exp(-14.0 * t)
    _write_wav(SOUNDS_DIR / "Vine Boom.wav", boom * 0.95)

    # 2. Airhorn
    t = np.linspace(0, 0.9, int(SR * 0.9), endpoint=False)
    horn = (
        np.sin(2 * np.pi * 392 * t)
        + 0.8 * np.sin(2 * np.pi * 493.88 * t)
        + 0.7 * np.sin(2 * np.pi * 587.33 * t)
        + 0.5 * np.sin(2 * np.pi * 784 * t)
    )
    horn = np.tanh(horn * 1.8) * np.minimum(1.0, t / 0.015) * np.minimum(1.0, (0.9 - t) / 0.05)
    _write_wav(SOUNDS_DIR / "Airhorn.wav", horn * 0.85)

    # 3. Bruhh (low descending formant buzz)
    t = np.linspace(0, 0.75, int(SR * 0.75), endpoint=False)
    f0 = 115.0 - 45.0 * (t / 0.75)
    saw = 2.0 * ((np.cumsum(f0) / SR) % 1.0) - 1.0
    sos = signal.butter(4, [200, 900], btype="band", fs=SR, output="sos")
    bruh = signal.sosfilt(sos, saw) * np.minimum(1.0, t / 0.03) * np.exp(-2.2 * t)
    _write_wav(SOUNDS_DIR / "Bruhh.wav", bruh / (np.max(np.abs(bruh)) + 1e-6) * 0.9)

    # 4. Discord Ping
    t = np.linspace(0, 0.55, int(SR * 0.55), endpoint=False)
    p1 = np.sin(2 * np.pi * 880 * t) * np.exp(-10 * t) * (t < 0.14)
    t2 = np.maximum(0.0, t - 0.11)
    p2 = np.sin(2 * np.pi * 1174.66 * t2) * np.exp(-8 * t2) * (t >= 0.11)
    _write_wav(SOUNDS_DIR / "Discord Ping.wav", (p1 + p2) * 0.75)

    # 5. XP Error
    t = np.linspace(0, 0.45, int(SR * 0.45), endpoint=False)
    err = (
        np.sin(2 * np.pi * 440 * t) * (t < 0.12)
        + np.sin(2 * np.pi * 311.13 * t) * (t >= 0.10)
    ) * np.exp(-6.5 * t)
    _write_wav(SOUNDS_DIR / "XP Error.wav", np.tanh(err * 1.4) * 0.85)

    # 6. Taco Bell Bong
    t = np.linspace(0, 1.6, int(SR * 1.6), endpoint=False)
    bell = (
        np.sin(2 * np.pi * 329.63 * t) * np.exp(-2.0 * t)
        + 0.7 * np.sin(2 * np.pi * 659.25 * t) * np.exp(-2.8 * t)
        + 0.4 * np.sin(2 * np.pi * 987.77 * t) * np.exp(-4.0 * t)
        + 0.25 * np.sin(2 * np.pi * 1318.5 * t) * np.exp(-6.0 * t)
    )
    _write_wav(SOUNDS_DIR / "Taco Bell.wav", bell / (np.max(np.abs(bell)) + 1e-6) * 0.9)

    # 7. Fart Reverb
    t = np.linspace(0, 1.3, int(SR * 1.3), endpoint=False)
    burst = (t < 0.38)
    f_f = 72.0 - 25.0 * (t / 0.38) + 12.0 * np.sin(2 * np.pi * 24 * t)
    ph = 2 * np.pi * np.cumsum(f_f) / SR
    raw_f = np.tanh(3.5 * np.sin(ph) + 0.6 * rng.standard_normal(len(t))) * burst
    rev = raw_f.copy()
    for d_ms, g in ((45, 0.55), (89, 0.45), (147, 0.35), (231, 0.25)):
        d = int(SR * d_ms / 1000)
        rev[d:] += g * rev[:-d]
    _write_wav(SOUNDS_DIR / "Fart Reverb.wav", rev / (np.max(np.abs(rev)) + 1e-6) * 0.9)

    # 8. Siren
    t = np.linspace(0, 1.2, int(SR * 1.2), endpoint=False)
    fs = 750.0 + 350.0 * np.sin(2 * np.pi * 2.5 * t)
    siren = np.tanh(1.5 * np.sin(2 * np.pi * np.cumsum(fs) / SR)) * np.minimum(1.0, (1.2 - t) / 0.05)
    _write_wav(SOUNDS_DIR / "Siren.wav", siren * 0.75)

    # 9. Buzzer
    t = np.linspace(0, 0.65, int(SR * 0.65), endpoint=False)
    buz = np.sign(np.sin(2 * np.pi * 110 * t)) * 0.5 + 0.4 * np.sin(2 * np.pi * 165 * t)
    _write_wav(SOUNDS_DIR / "Buzzer.wav", buz * np.minimum(1.0, (0.65 - t) / 0.03) * 0.75)

    # 10. Sad Trombone
    notes = [(311.13, 0.32), (293.66, 0.32), (277.18, 0.32), (261.63, 0.75)]
    segs = []
    for idx, (freq, dur) in enumerate(notes):
        nt = np.linspace(0, dur, int(SR * dur), endpoint=False)
        if idx == 3:
            freq_arr = freq * (1.0 - 0.08 * (nt / dur)) + 4.0 * np.sin(2 * np.pi * 6 * nt)
        else:
            freq_arr = np.full_like(nt, freq)
        saw = 2.0 * ((np.cumsum(freq_arr) / SR) % 1.0) - 1.0
        sos = signal.butter(3, 1200, btype="low", fs=SR, output="sos")
        seg = signal.sosfilt(sos, saw) * np.minimum(1.0, nt / 0.02) * np.minimum(1.0, (dur - nt) / 0.05)
        segs.append(seg)
    trom = np.concatenate(segs)
    _write_wav(SOUNDS_DIR / "Sad Trombone.wav", trom / (np.max(np.abs(trom)) + 1e-6) * 0.85)


def decode_audio_file(path: Path) -> np.ndarray | None:
    try:
        res = subprocess.run(
            [
                "ffmpeg", "-hide_banner", "-loglevel", "error",
                "-i", str(path), "-f", "f32le", "-acodec", "pcm_f32le",
                "-ac", "1", "-ar", str(SR), "-",
            ],
            capture_output=True,
            check=False,
        )
        if res.returncode != 0 or not res.stdout:
            return None
        arr = np.frombuffer(res.stdout, dtype=np.float32).copy()
        return arr if len(arr) > 0 else None
    except Exception:
        return None


class PitchShifter:
    """Low-latency dual-tap overlap-add pitch shifter."""

    def __init__(self, buf_len: int = 4096):
        self.buf_len = buf_len
        self.buf = np.zeros(buf_len, dtype=np.float32)
        self.w_idx = 0
        self.phase = 0.0
        self.window_len = 1536

    def process(self, x: np.ndarray, semitones: float) -> np.ndarray:
        if abs(semitones) < 0.05:
            return x
        ratio = 2.0 ** (semitones / 12.0)
        n = len(x)
        out = np.empty(n, dtype=np.float32)
        # Write block into circular buffer
        idx = (self.w_idx + np.arange(n)) % self.buf_len
        self.buf[idx] = x

        # Dual-tap variable delay
        step = (1.0 - ratio) / self.window_len
        phases = (self.phase + step * np.arange(n)) % 1.0
        self.phase = float((self.phase + step * n) % 1.0)

        d1 = phases * self.window_len + 64.0
        d2 = ((phases + 0.5) % 1.0) * self.window_len + 64.0

        w_pos = (self.w_idx + np.arange(n, dtype=np.float32))
        p1 = (w_pos - d1) % self.buf_len
        p2 = (w_pos - d2) % self.buf_len

        i1 = p1.astype(np.int32)
        f1 = p1 - i1
        s1 = self.buf[i1] * (1.0 - f1) + self.buf[(i1 + 1) % self.buf_len] * f1

        i2 = p2.astype(np.int32)
        f2 = p2 - i2
        s2 = self.buf[i2] * (1.0 - f2) + self.buf[(i2 + 1) % self.buf_len] * f2

        w1 = 0.5 - 0.5 * np.cos(2.0 * np.pi * phases)
        w2 = 1.0 - w1
        out[:] = s1 * w1 + s2 * w2
        self.w_idx = (self.w_idx + n) % self.buf_len
        return out


class AudioEngine:
    def __init__(self):
        self.lock = threading.Lock()
        self.cfg = dict(DEFAULT_CONFIG)
        self._load_config()
        self.sounds: list[dict] = []
        self.sound_cache: dict[str, np.ndarray] = {}
        self.playing: list[dict] = []  # {id, name, data, pos, loop, vol}
        self.play_seq = 0

        self.hw_sources: list[dict] = []
        self.active_source = ""
        self.recording_clip = False
        self.rec_chunks: list[np.ndarray] = []

        self.in_peak = 0.0
        self.out_peak = 0.0
        self.clipping = False
        self.running = True

        # DSP states
        self.pitch_shifter = PitchShifter()
        self.sos_bass = signal.butter(2, 140.0, btype="low", fs=SR, output="sos")
        self.zi_bass = signal.sosfilt_zi(self.sos_bass) * 0.0
        self.sos_dog = signal.butter(3, [320.0, 2700.0], btype="band", fs=SR, output="sos")
        self.zi_dog = signal.sosfilt_zi(self.sos_dog) * 0.0
        self.sos_radio = signal.butter(3, [420.0, 2900.0], btype="band", fs=SR, output="sos")
        self.zi_radio = signal.sosfilt_zi(self.sos_radio) * 0.0

        self.echo_len = int(SR * 0.22)
        self.echo_buf = np.zeros(self.echo_len, dtype=np.float32)
        self.echo_idx = 0

        self.rev_delays = [int(SR * ms / 1000.0) for ms in (31, 47, 73, 109)]
        self.rev_bufs = [np.zeros(d, dtype=np.float32) for d in self.rev_delays]
        self.rev_idxs = [0] * len(self.rev_delays)

        self.ring_phase = 0.0
        self.gate_env = 1.0
        self.rng = np.random.default_rng(7)

        self.pa = PulseClient(b"soundfcker")
        self.pa_in = None
        self.pa_out = None
        self.pa_mon = None
        self.cur_pa_source = None
        self.cur_mon_sink = None
        self._last_mon_sink_check = 0.0
        self._prev_mon_enabled = bool(self.cfg["monitor_enabled"])
        self._zero_mon = np.zeros((BLOCK, 2), dtype=np.float32)

        self.refresh_sounds()
        self.refresh_sources()

    def _load_config(self) -> None:
        try:
            if CONFIG_PATH.exists():
                saved = json.loads(CONFIG_PATH.read_text())
                for k, v in saved.items():
                    if k in self.cfg:
                        self.cfg[k] = v
        except Exception:
            pass

    def save_config(self) -> None:
        try:
            DATA_DIR.mkdir(parents=True, exist_ok=True)
            CONFIG_PATH.write_text(json.dumps(self.cfg, indent=2))
        except Exception:
            pass

    def refresh_sources(self) -> None:
        self.hw_sources = list_hw_sources()
        self.active_source = pick_hw_source(self.cfg.get("input_source", ""))

    def refresh_sounds(self) -> None:
        SOUNDS_DIR.mkdir(parents=True, exist_ok=True)
        items = []
        for p in sorted(SOUNDS_DIR.iterdir(), key=lambda x: x.name.lower()):
            if p.is_file() and p.suffix.lower() in AUDIO_EXTS:
                items.append({
                    "name": p.stem,
                    "filename": p.name,
                    "path": str(p),
                    "size": p.stat().st_size,
                })
        with self.lock:
            self.sounds = items

    def _get_sound_data(self, path_str: str) -> np.ndarray | None:
        if path_str in self.sound_cache:
            return self.sound_cache[path_str]
        arr = decode_audio_file(Path(path_str))
        if arr is not None:
            self.sound_cache[path_str] = arr
        return arr

    def play_sound(self, path_str: str, name: str | None = None, loop: bool | None = None) -> None:
        arr = self._get_sound_data(path_str)
        if arr is None:
            return
        with self.lock:
            if not self.cfg["sb_overlap"]:
                self.playing.clear()
            self.play_seq += 1
            self.playing.append({
                "id": self.play_seq,
                "name": name or Path(path_str).stem,
                "path": path_str,
                "data": arr,
                "pos": 0.0,
                "loop": self.cfg["sb_loop"] if loop is None else bool(loop),
            })

    def play_array(self, arr: np.ndarray, name: str) -> None:
        with self.lock:
            self.play_seq += 1
            self.playing.append({
                "id": self.play_seq,
                "name": name,
                "path": "",
                "data": arr.astype(np.float32),
                "pos": 0.0,
                "loop": False,
            })

    def stop_all(self) -> None:
        with self.lock:
            self.playing.clear()

    def stop_sound(self, path_str: str) -> None:
        with self.lock:
            self.playing = [p for p in self.playing if p.get("path") != path_str]

    @staticmethod
    def _monitor_target_sink() -> str | None:
        hw_file = RUNTIME / "tyme-sfx.hw_sink"
        try:
            if hw_file.exists():
                name = hw_file.read_text().strip()
                if name:
                    return name
        except Exception:
            pass
        return None

    def _open_streams(self) -> None:
        battr_in = PA_BufferAttr(BLOCK * 4 * 2, 0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF, BLOCK * 4)
        fb_st = 8  # 2ch * float32
        battr_out = PA_BufferAttr(BLOCK * fb_st * 2, BLOCK * fb_st, 0, BLOCK * fb_st // 2, 0xFFFFFFFF)

        if self.pa_out is None:
            self.pa_out = self.pa.open_playback(b"soundfcker-out", b"virt_mic", 2, battr_out)

        want_src = self.active_source if (self.cfg["mic_passthrough"] and self.cfg["enabled"]) else None
        if want_src != self.cur_pa_source:
            if self.pa_in is not None:
                self.pa.close_stream(self.pa_in)
                self.pa_in = None
            if want_src:
                self.pa_in = self.pa.open_record(b"soundfcker-in", want_src.encode(), 1, battr_in)
            self.cur_pa_source = want_src

    def _ensure_mon_stream(self, want_mon: bool) -> None:
        mon_sink = self._monitor_target_sink() if want_mon else None
        if (want_mon and self.pa_mon is None) or (not want_mon and self.pa_mon is not None) or (want_mon and mon_sink != self.cur_mon_sink):
            if self.pa_mon is not None:
                self.pa.close_stream(self.pa_mon)
                self.pa_mon = None
            if want_mon:
                fb_st = 8
                battr_mon = PA_BufferAttr(
                    BLOCK * fb_st * 2,
                    BLOCK * fb_st,
                    0,
                    BLOCK * fb_st // 2,
                    0xFFFFFFFF,
                )
                dev = mon_sink.encode() if mon_sink else None
                self.pa_mon = self.pa.open_playback(b"soundfcker-monitor", dev, 2, battr_mon)
            self.cur_mon_sink = mon_sink

    def _process_mic_dsp(self, x: np.ndarray, cfg: dict) -> np.ndarray:
        # 1. Noise gate
        gate_amt = float(cfg["noise_gate"])
        if gate_amt > 0.01:
            rms = float(np.sqrt(np.mean(x * x) + 1e-12))
            thresh = 0.002 + gate_amt * 0.06
            target = 1.0 if rms >= thresh else 0.0
            self.gate_env = 0.85 * self.gate_env + 0.15 * target
            x = x * self.gate_env

        # 2. Voice changer preset + pitch
        preset = cfg["voice_preset"]
        pitch = float(cfg["pitch_semitones"])
        if preset == "deep" and abs(pitch) < 0.05:
            pitch = -4.5
        elif preset == "chipmunk" and abs(pitch) < 0.05:
            pitch = 6.5
        elif preset == "demon" and abs(pitch) < 0.05:
            pitch = -8.0

        if abs(pitch) >= 0.05:
            x = self.pitch_shifter.process(x, pitch)

        if preset == "demon":
            x = np.tanh(x * 2.2)
        elif preset == "robot":
            t_ph = (self.ring_phase + np.arange(BLOCK) * (95.0 / SR)) % 1.0
            self.ring_phase = float((self.ring_phase + BLOCK * (95.0 / SR)) % 1.0)
            x = x * (0.35 + 0.65 * np.sign(np.sin(2 * np.pi * t_ph)))
        elif preset == "radio":
            x, self.zi_radio = signal.sosfilt(self.sos_radio, x, zi=self.zi_radio)
            x = np.tanh(x * 3.5) * 0.75 + self.rng.standard_normal(BLOCK).astype(np.float32) * 0.008
        elif preset == "megaphone":
            x, self.zi_radio = signal.sosfilt(self.sos_radio, x, zi=self.zi_radio)
            x = np.clip(x * 4.5, -0.85, 0.85)
        elif preset == "alien":
            t_ph = (self.ring_phase + np.arange(BLOCK) * (42.0 / SR)) % 1.0
            self.ring_phase = float((self.ring_phase + BLOCK * (42.0 / SR)) % 1.0)
            x = x * np.sin(2 * np.pi * t_ph) * 1.4

        # 3. Bass Boost
        bass = float(cfg["fx_bass"])
        if bass > 0.01:
            low, self.zi_bass = signal.sosfilt(self.sos_bass, x, zi=self.zi_bass)
            x = x + low * (bass * 4.5)

        # 4. Ring Mod FX
        rm = float(cfg["fx_ringmod"])
        if rm > 0.01:
            t_ph = (self.ring_phase + np.arange(BLOCK) * (130.0 / SR)) % 1.0
            self.ring_phase = float((self.ring_phase + BLOCK * (130.0 / SR)) % 1.0)
            mod = np.sin(2 * np.pi * t_ph)
            x = x * (1.0 - rm) + (x * mod) * rm

        # 5. Bitcrush FX
        bc = float(cfg["fx_bitcrush"])
        if bc > 0.01:
            hold = max(1, int(1 + bc * 14))
            if hold > 1:
                x = np.repeat(x[::hold], hold)[:BLOCK]
            levels = max(4.0, 2.0 ** (12.0 - bc * 9.0))
            x = np.round(x * levels) / levels

        # 6. Dogshit Micer
        if cfg["dogshit_enabled"]:
            amt = max(0.1, float(cfg["dogshit_amount"]))
            x, self.zi_dog = signal.sosfilt(self.sos_dog, x, zi=self.zi_dog)
            hold = max(2, int(2 + amt * 8))
            x = np.repeat(x[::hold], hold)[:BLOCK]
            levels = max(4.0, 2.0 ** (8.0 - amt * 4.5))
            x = np.round(x * levels) / levels
            drive = 2.0 + amt * 18.0
            x = np.clip(x * drive + 0.08 * amt, -0.9, 0.9)
            if self.rng.random() < 0.25 * amt:
                x += self.rng.standard_normal(BLOCK).astype(np.float32) * (0.04 * amt)

        # 7. Echo
        echo = float(cfg["fx_echo"])
        if echo > 0.01:
            fb = min(0.75, 0.25 + echo * 0.5)
            idx = (self.echo_idx + np.arange(BLOCK)) % self.echo_len
            delayed = self.echo_buf[idx]
            self.echo_buf[idx] = np.clip(x + delayed * fb, -2.0, 2.0)
            self.echo_idx = (self.echo_idx + BLOCK) % self.echo_len
            x = x + delayed * echo

        # 8. Reverb
        rev = float(cfg["fx_reverb"])
        if rev > 0.01:
            wet = np.zeros(BLOCK, dtype=np.float32)
            for i, d_len in enumerate(self.rev_delays):
                buf = self.rev_bufs[i]
                r_idx = (self.rev_idxs[i] + np.arange(BLOCK)) % d_len
                d_sig = buf[r_idx]
                buf[r_idx] = np.clip(x + d_sig * 0.55, -2.0, 2.0)
                self.rev_idxs[i] = (self.rev_idxs[i] + BLOCK) % d_len
                wet += d_sig * 0.25
            x = x + wet * (rev * 1.4)

        # 9. Gain + Loudmic
        gain = float(cfg["mic_gain"])
        if cfg["loudmic"]:
            gain = max(gain, 1.0) * 20.0
        return x * gain

    def _mix_soundboard(self, cfg: dict) -> np.ndarray:
        mix = np.zeros(BLOCK, dtype=np.float32)
        speed = max(0.25, min(3.0, float(cfg["sb_speed"])))
        sb_vol = float(cfg["sb_volume"])
        with self.lock:
            kept = []
            for p in self.playing:
                data = p["data"]
                n_data = len(data)
                pos = float(p["pos"])
                indices = pos + np.arange(BLOCK, dtype=np.float32) * speed
                if p["loop"]:
                    indices = indices % n_data
                    i0 = indices.astype(np.int32)
                    frac = indices - i0
                    i1 = (i0 + 1) % n_data
                    chunk = data[i0] * (1.0 - frac) + data[i1] * frac
                    p["pos"] = float((pos + BLOCK * speed) % n_data)
                    mix += chunk
                    kept.append(p)
                else:
                    valid = indices < (n_data - 1)
                    if np.any(valid):
                        v_idx = indices[valid]
                        i0 = v_idx.astype(np.int32)
                        frac = v_idx - i0
                        chunk = data[i0] * (1.0 - frac) + data[i0 + 1] * frac
                        mix[:len(chunk)] += chunk
                    new_pos = pos + BLOCK * speed
                    if new_pos < n_data - 1:
                        p["pos"] = float(new_pos)
                        kept.append(p)
            self.playing = kept
        return mix * sb_vol

    def audio_loop(self) -> None:
        in_buf = np.zeros(BLOCK, dtype=np.float32)
        while self.running:
            with self.lock:
                cfg = dict(self.cfg)
            if not cfg["enabled"]:
                time.sleep(0.05)
                continue
            try:
                self._open_streams()
                now = time.monotonic()
                if self.pa_mon is None or (now - self._last_mon_sink_check >= 0.5):
                    self._ensure_mon_stream(True)
                    self._last_mon_sink_check = now
            except Exception:
                time.sleep(0.3)
                continue

            if self.pa_in is not None:
                if not self.pa.read_block(self.pa_in, BLOCK * 4, in_buf):
                    self.pa.close_stream(self.pa_in)
                    self.pa_in = None
                    self.cur_pa_source = None
                    in_buf.fill(0.0)
            else:
                in_buf.fill(0.0)
                time.sleep(BLOCK / SR)

            self.in_peak = float(np.max(np.abs(in_buf)))

            if self.recording_clip:
                self.rec_chunks.append(in_buf.copy())

            mic_proc = self._process_mic_dsp(in_buf, cfg) if cfg["mic_passthrough"] else np.zeros(BLOCK, dtype=np.float32)
            sb_mix = self._mix_soundboard(cfg)

            combined = mic_proc + sb_mix
            self.clipping = bool(np.max(np.abs(combined)) > 1.0)
            if cfg["clip_mode"] == "soft":
                out_mono = np.tanh(combined).astype(np.float32)
            else:
                out_mono = np.clip(combined, -1.0, 1.0).astype(np.float32)

            self.out_peak = float(np.max(np.abs(out_mono)))

            st = np.column_stack((out_mono, out_mono)).astype(np.float32)
            if self.pa_out is not None:
                if not self.pa.write_nonblock(self.pa_out, st):
                    self.pa.close_stream(self.pa_out)
                    self.pa_out = None

            with self.lock:
                mon_on = bool(self.cfg["monitor_enabled"])
                mon_vol = float(self.cfg["monitor_volume"])
            if self.pa_mon is not None:
                if mon_on and not self._prev_mon_enabled:
                    self.pa.flush_stream(self.pa_mon)
                self._prev_mon_enabled = mon_on
                if mon_on:
                    mon_vol = max(0.0, min(1.0, mon_vol))
                    mon_st = np.clip(st * mon_vol, -0.95, 0.95).astype(np.float32)
                else:
                    mon_st = self._zero_mon
                if not self.pa.write_nonblock(self.pa_mon, mon_st):
                    self.pa.close_stream(self.pa_mon)
                    self.pa_mon = None

    def write_state(self) -> None:
        with self.lock:
            payload = {
                "running": True,
                "config": dict(self.cfg),
                "sounds": list(self.sounds),
                "playing": [{"id": p["id"], "name": p["name"], "path": p["path"]} for p in self.playing],
                "sources": list(self.hw_sources),
                "active_source": self.active_source,
                "default_source": pactl("get-default-source"),
                "recording": self.recording_clip,
                "sounds_dir": str(SOUNDS_DIR),
            }
        try:
            tmp = STATE_PATH.with_suffix(".tmp")
            tmp.write_text(json.dumps(payload))
            tmp.replace(STATE_PATH)
        except Exception:
            pass

    def meter_loop(self) -> None:
        last_playing_cnt = -1
        while self.running:
            with self.lock:
                p_cnt = len(self.playing)
            if p_cnt != last_playing_cnt:
                last_playing_cnt = p_cnt
                self.write_state()
            try:
                tmp = METER_PATH.with_suffix(".tmp")
                tmp.write_text(json.dumps({
                    "in": round(self.in_peak, 3),
                    "out": round(self.out_peak, 3),
                    "clip": self.clipping,
                }))
                tmp.replace(METER_PATH)
            except Exception:
                pass
            time.sleep(0.08)

    def handle_cmd(self, cmd: dict) -> None:
        op = cmd.get("op", "")
        if op == "set_config":
            updates = cmd.get("values") or {}
            with self.lock:
                for k, v in updates.items():
                    if k in self.cfg:
                        self.cfg[k] = v
                if "input_source" in updates:
                    self.active_source = pick_hw_source(str(updates["input_source"]))
            self.save_config()
            self.write_state()
        elif op == "play":
            self.play_sound(str(cmd.get("path", "")), cmd.get("name"), cmd.get("loop"))
            self.write_state()
        elif op == "stop_sound":
            self.stop_sound(str(cmd.get("path", "")))
            self.write_state()
        elif op == "stop_all":
            self.stop_all()
            self.write_state()
        elif op == "refresh":
            self.refresh_sounds()
            self.refresh_sources()
            self.write_state()
        elif op == "delete_sound":
            p = Path(str(cmd.get("path", "")))
            if p.exists() and p.parent == SOUNDS_DIR:
                self.stop_sound(str(p))
                self.sound_cache.pop(str(p), None)
                p.unlink(missing_ok=True)
                self.refresh_sounds()
                self.write_state()
        elif op == "speak":
            text = str(cmd.get("text", "")).strip()
            if text:
                voice = str(cmd.get("voice") or self.cfg.get("tts_voice", "normal"))
                threading.Thread(target=self._tts_play, args=(text, voice), daemon=True).start()
        elif op == "rec_start":
            self.rec_chunks = []
            self.recording_clip = True
            self.write_state()
        elif op == "rec_stop":
            self.recording_clip = False
            if self.rec_chunks:
                arr = np.concatenate(self.rec_chunks)
                self.rec_chunks = []
                ts = time.strftime("%H%M%S")
                name = str(cmd.get("name") or f"MicClip_{ts}").strip()
                safe = "".join(c for c in name if c.isalnum() or c in (" ", "_", "-")).strip() or f"MicClip_{ts}"
                _write_wav(SOUNDS_DIR / f"{safe}.wav", arr)
                self.refresh_sounds()
            self.write_state()
        elif op == "use_virt_mic":
            ensure_virtual_mic()
            pactl("set-default-source", "virt_mic_mic")
            self.write_state()
        elif op == "restore_mic":
            self.refresh_sources()
            if self.active_source:
                pactl("set-default-source", self.active_source)
            self.write_state()

    @staticmethod
    def _resample_pitch(arr: np.ndarray, factor: float) -> np.ndarray:
        if len(arr) < 4 or abs(factor - 1.0) < 0.02:
            return arr
        n_out = max(4, int(len(arr) / factor))
        x_old = np.linspace(0.0, 1.0, len(arr), dtype=np.float32)
        x_new = np.linspace(0.0, 1.0, n_out, dtype=np.float32)
        return np.interp(x_new, x_old, arr).astype(np.float32)

    @staticmethod
    def _apply_tts_fx(arr: np.ndarray, fx: str) -> np.ndarray:
        if fx == "none" or len(arr) == 0:
            return arr
        if fx == "scream":
            # Pitch up + aggressive overdrive + room slapback so it genuinely screams
            x = AudioEngine._resample_pitch(arr, 1.26)
            t = np.arange(len(x), dtype=np.float32) / SR
            jitter = 0.80 + 0.35 * np.sin(2.0 * np.pi * 33.0 * t)
            x = np.tanh(x * 8.0) * jitter
            sos = signal.butter(2, [420.0, 5600.0], btype="band", fs=SR, output="sos")
            x = signal.sosfilt(sos, x).astype(np.float32)
            d = int(SR * 0.024)
            if len(x) > d:
                x[d:] += 0.35 * x[:-d]
            return np.clip(np.tanh(x * 3.8) * 0.96, -0.98, 0.98).astype(np.float32)
        if fx == "ai_ahh":
            # Classic synthetic "AI ahh" metallic vocoder shimmer + tight formant polish
            t = np.arange(len(arr), dtype=np.float32) / SR
            mod = 0.72 + 0.28 * np.sin(2.0 * np.pi * 115.0 * t)
            comb_d = int(SR * 0.0042)
            comb = arr.copy()
            if len(arr) > comb_d:
                comb[comb_d:] += 0.42 * arr[:-comb_d]
            x = comb * mod
            sos = signal.butter(2, [240.0, 6200.0], btype="band", fs=SR, output="sos")
            x = signal.sosfilt(sos, x).astype(np.float32)
            return np.clip(x * 1.45, -0.95, 0.95).astype(np.float32)
        if fx == "demon":
            x = AudioEngine._resample_pitch(arr, 0.68)
            d = int(SR * 0.036)
            out = np.tanh(x * 2.8).astype(np.float32)
            if len(out) > d:
                out[d:] = np.clip(out[d:] + 0.48 * out[:-d], -0.98, 0.98)
            sos = signal.butter(2, 1500.0, btype="low", fs=SR, output="sos")
            return signal.sosfilt(sos, out).astype(np.float32)
        if fx == "xbox":
            t = np.arange(len(arr), dtype=np.float32) / SR
            sos = signal.butter(3, [320.0, 2400.0], btype="band", fs=SR, output="sos")
            x = signal.sosfilt(sos, arr).astype(np.float32)
            x = np.round(x * 10.0) / 10.0
            return np.clip(np.tanh(x * 5.0), -0.98, 0.98).astype(np.float32)
        if fx == "hall":
            out = arr.copy()
            for ms, g in ((37, 0.35), (67, 0.25), (103, 0.18)):
                d = int(SR * ms / 1000.0)
                if len(out) > d:
                    out[d:] += g * arr[:-d]
            return np.clip(out * 0.85, -0.95, 0.95).astype(np.float32)
        if fx == "tremolo":
            t = np.arange(len(arr), dtype=np.float32) / SR
            lfo = 0.60 + 0.40 * np.sin(2.0 * np.pi * 16.0 * t)
            return np.clip(arr * lfo * 1.2, -0.95, 0.95).astype(np.float32)
        if fx == "whisper":
            sos = signal.butter(2, 950.0, btype="high", fs=SR, output="sos")
            x = signal.sosfilt(sos, arr).astype(np.float32)
            return np.clip(x * 1.7, -0.95, 0.95).astype(np.float32)
        if fx == "robot":
            t = np.arange(len(arr), dtype=np.float32) / SR
            ring = np.sin(2.0 * np.pi * 68.0 * t)
            x = arr * (0.40 + 0.60 * ring)
            x = np.round(x * 14.0) / 14.0
            return np.clip(x * 1.45, -0.95, 0.95).astype(np.float32)
        if fx == "drive":
            return np.clip(np.tanh(arr * 3.0) * 0.9, -0.95, 0.95).astype(np.float32)
        if fx == "bright":
            x = AudioEngine._resample_pitch(arr, 1.38)
            sos = signal.butter(2, 420.0, btype="high", fs=SR, output="sos")
            x = signal.sosfilt(sos, x).astype(np.float32)
            return np.clip(x * 1.3, -0.95, 0.95).astype(np.float32)
        return arr

    def _tts_play(self, text: str, voice: str = "normal") -> None:
        if voice == "random":
            pool = [k for k in TTS_VOICES if k != "normal"]
            chosen = pool[int(self.rng.integers(0, len(pool)))]
            ev, pitch, speed, amp, fx = TTS_VOICES[chosen]
            label = chosen
        elif voice == "chaos":
            ev = _CHAOS_VARIANTS[int(self.rng.integers(0, len(_CHAOS_VARIANTS)))]
            pitch = int(self.rng.integers(5, 98))
            speed = int(self.rng.integers(110, 260))
            amp = int(self.rng.integers(110, 201))
            fxs = ("scream", "ai_ahh", "demon", "xbox", "hall", "tremolo", "robot", "drive")
            fx = fxs[int(self.rng.integers(0, len(fxs)))]
            label = "chaos"
        else:
            ev, pitch, speed, amp, fx = TTS_VOICES.get(voice, TTS_VOICES["normal"])
            label = voice

        res = subprocess.run(
            ["espeak-ng", "-v", ev, "-p", str(pitch), "-s", str(speed), "-a", str(amp), "--stdout", text],
            capture_output=True,
            check=False,
        )
        if res.returncode != 0 or not res.stdout:
            return
        ff = subprocess.run(
            ["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", "-", "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"],
            input=res.stdout,
            capture_output=True,
            check=False,
        )
        if ff.returncode == 0 and ff.stdout:
            arr = np.frombuffer(ff.stdout, dtype=np.float32).copy()
            arr = self._apply_tts_fx(arr, fx)
            self.play_array(arr, f"TTS[{label}]: {text[:14]}")
            self.write_state()


def socket_loop(engine: AudioEngine) -> None:
    if SOCK_PATH.exists():
        SOCK_PATH.unlink()
    with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as s:
        s.bind(str(SOCK_PATH))
        os.chmod(SOCK_PATH, 0o600)
        while engine.running:
            data, _ = s.recvfrom(65536)
            try:
                cmd = json.loads(data.decode("utf-8", "ignore"))
                if isinstance(cmd, dict):
                    engine.handle_cmd(cmd)
            except Exception:
                pass


def main() -> int:
    RUNTIME.mkdir(parents=True, exist_ok=True)
    lock_fd = os.open(LOCK_PATH, os.O_CREAT | os.O_RDWR, 0o600)
    try:
        fcntl.flock(lock_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        return 0

    ensure_virtual_mic()
    generate_starter_sounds()
    engine = AudioEngine()
    engine.write_state()

    threading.Thread(target=engine.audio_loop, daemon=True).start()
    threading.Thread(target=engine.meter_loop, daemon=True).start()
    socket_loop(engine)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
