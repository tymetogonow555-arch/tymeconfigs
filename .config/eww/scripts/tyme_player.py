#!/usr/bin/env python3
"""Headless MPRIS2 + GStreamer audio player daemon for Eww."""

from pathlib import Path
import signal
import sys
import time
import urllib.parse

import dbus
import dbus.mainloop.glib
import dbus.service
import gi

gi.require_version("Gst", "1.0")
from gi.repository import GLib, Gst

BUS_NAME = "org.mpris.MediaPlayer2.tyme"
OBJ_PATH = "/org/mpris/MediaPlayer2"
IFACE_ROOT = "org.mpris.MediaPlayer2"
IFACE_PLAYER = "org.mpris.MediaPlayer2.Player"
IFACE_PROPS = "org.freedesktop.DBus.Properties"
IFACE_TYME = "org.tyme.MusicPlayer"


class TymeMprisPlayer(dbus.service.Object):
    def __init__(self, bus: dbus.SessionBus, loop: GLib.MainLoop):
        bus_name = dbus.service.BusName(BUS_NAME, bus=bus, do_not_queue=True)
        super().__init__(bus_name, OBJ_PATH)
        self.loop = loop

        Gst.init(None)
        self.playbin = Gst.ElementFactory.make("playbin", "tyme_playbin")
        # Audio-only: discard video if a container happens to have one
        fakesink = Gst.ElementFactory.make("fakesink", "null_video")
        if fakesink is not None:
            self.playbin.set_property("video-sink", fakesink)
        self.playbin.connect("source-setup", self._on_source_setup)

        bus_gst = self.playbin.get_bus()
        bus_gst.add_signal_watch()
        bus_gst.connect("message::eos", self._on_eos)
        bus_gst.connect("message::error", self._on_error)
        bus_gst.connect("message::tag", self._on_tag)
        bus_gst.connect("message::duration-changed", self._on_duration_changed)

        self.queue: list[dict] = []
        self.q_idx = -1
        self.track_seq = 0
        self.playback_status = "Stopped"
        self.volume = 1.0
        self.user_agent = ""
        self.duration_us = 0
        self.title = "Nothing Playing"
        self.artist = "Tyme Music"
        self.art_url = ""
        self.page_url = ""
        self._seek_hint_us: int | None = None
        self._seek_hint_ts = 0.0

    def _on_source_setup(self, _playbin, src) -> None:
        if self.user_agent and src.find_property("user-agent") is not None:
            src.set_property("user-agent", self.user_agent)

    def _track_id(self) -> dbus.ObjectPath:
        return dbus.ObjectPath(f"/org/tyme/Track/{self.track_seq}")

    def _build_metadata(self) -> dbus.Dictionary:
        dur = self.duration_us
        if dur <= 0:
            ok, d_ns = self.playbin.query_duration(Gst.Format.TIME)
            if ok and d_ns > 0:
                dur = int(d_ns // 1000)
                self.duration_us = dur
        meta = dbus.Dictionary(
            {
                "mpris:trackid": self._track_id(),
                "mpris:length": dbus.Int64(max(0, dur)),
                "xesam:title": dbus.String(self.title),
                "xesam:artist": dbus.Array([dbus.String(self.artist)], signature="s"),
            },
            signature="sv",
        )
        if self.art_url:
            meta["mpris:artUrl"] = dbus.String(self.art_url)
        if self.page_url:
            meta["xesam:url"] = dbus.String(self.page_url)
        return meta

    def _emit_props(self, changed: dict) -> None:
        self.PropertiesChanged(IFACE_PLAYER, changed, [])

    def _current_pos_us(self) -> int:
        if self._seek_hint_us is not None and (time.monotonic() - self._seek_hint_ts) < 0.35:
            return self._seek_hint_us
        ok, pos_ns = self.playbin.query_position(Gst.Format.TIME)
        if ok and pos_ns >= 0:
            return int(pos_ns // 1000)
        return self._seek_hint_us or 0

    def _load_item(self, item: dict) -> None:
        self.playbin.set_state(Gst.State.NULL)
        self.track_seq += 1
        self.user_agent = item.get("user_agent", "")
        self.title = item.get("title") or "Unknown Track"
        self.artist = item.get("artist") or "Tyme Music"
        self.art_url = item.get("art_url", "")
        self.page_url = item.get("page_url", "") or item.get("stream_uri", "")
        dur_s = float(item.get("duration_s", 0.0) or 0.0)
        self.duration_us = int(dur_s * 1_000_000) if dur_s > 0 else 0
        self._seek_hint_us = 0
        self._seek_hint_ts = time.monotonic()

        self.playbin.set_property("uri", item["stream_uri"])
        self.playbin.set_property("volume", self.volume)
        self.playbin.set_state(Gst.State.PLAYING)
        self.playback_status = "Playing"
        self._emit_props({
            "PlaybackStatus": dbus.String(self.playback_status),
            "Metadata": self._build_metadata(),
        })

    def _on_eos(self, _bus, _msg) -> None:
        if 0 <= self.q_idx + 1 < len(self.queue):
            self.q_idx += 1
            self._load_item(self.queue[self.q_idx])
        else:
            self.playbin.set_state(Gst.State.PAUSED)
            self.playbin.seek_simple(Gst.Format.TIME, Gst.SeekFlags.FLUSH | Gst.SeekFlags.ACCURATE, 0)
            self._seek_hint_us = 0
            self._seek_hint_ts = time.monotonic()
            self.playback_status = "Paused"
            self._emit_props({"PlaybackStatus": dbus.String(self.playback_status)})

    def _on_error(self, _bus, msg) -> None:
        err, dbg = msg.parse_error()
        sys.stderr.write(f"tyme_player gst error: {err} ({dbg})\n")
        self.playbin.set_state(Gst.State.NULL)
        self.playback_status = "Stopped"
        self._emit_props({"PlaybackStatus": dbus.String(self.playback_status)})

    def _on_tag(self, _bus, msg) -> None:
        tags = msg.parse_tag()
        updated = False
        ok_t, t_val = tags.get_string("title")
        if ok_t and t_val and (self.title == "Unknown Track" or self.page_url.startswith("file://")):
            self.title = t_val
            updated = True
        ok_a, a_val = tags.get_string("artist")
        if ok_a and a_val and (self.artist == "Local File" or self.page_url.startswith("file://")):
            self.artist = a_val
            updated = True
        if updated:
            self._emit_props({"Metadata": self._build_metadata()})

    def _on_duration_changed(self, _bus, _msg) -> None:
        ok, d_ns = self.playbin.query_duration(Gst.Format.TIME)
        if ok and d_ns > 0:
            self.duration_us = int(d_ns // 1000)
            self._emit_props({"Metadata": self._build_metadata()})

    def _seek_to_us(self, target_us: int) -> None:
        if self.duration_us <= 0:
            ok, d_ns = self.playbin.query_duration(Gst.Format.TIME)
            if ok and d_ns > 0:
                self.duration_us = int(d_ns // 1000)
        if self.duration_us > 0:
            target_us = max(0, min(self.duration_us, int(target_us)))
        else:
            target_us = max(0, int(target_us))
        self._seek_hint_us = target_us
        self._seek_hint_ts = time.monotonic()
        self.playbin.seek_simple(
            Gst.Format.TIME,
            Gst.SeekFlags.FLUSH | Gst.SeekFlags.ACCURATE,
            target_us * 1000,
        )
        self.Seeked(dbus.Int64(target_us))

    # --- org.tyme.MusicPlayer ---
    @dbus.service.method(IFACE_TYME, in_signature="sssssds", out_signature="")
    def LoadTrack(self, stream_uri, title, artist, art_url, page_url, duration_s, user_agent):
        item = {
            "stream_uri": str(stream_uri),
            "title": str(title),
            "artist": str(artist),
            "art_url": str(art_url),
            "page_url": str(page_url),
            "duration_s": float(duration_s),
            "user_agent": str(user_agent),
        }
        # Trim forward history when starting a new explicit selection
        if 0 <= self.q_idx < len(self.queue) - 1:
            self.queue = self.queue[: self.q_idx + 1]
        self.queue.append(item)
        if len(self.queue) > 50:
            self.queue = self.queue[-50:]
        self.q_idx = len(self.queue) - 1
        self._load_item(item)

    # --- org.mpris.MediaPlayer2 ---
    @dbus.service.method(IFACE_ROOT, in_signature="", out_signature="")
    def Raise(self):
        pass

    @dbus.service.method(IFACE_ROOT, in_signature="", out_signature="")
    def Quit(self):
        self.playbin.set_state(Gst.State.NULL)
        self.loop.quit()

    # --- org.mpris.MediaPlayer2.Player ---
    @dbus.service.method(IFACE_PLAYER, in_signature="", out_signature="")
    def Play(self):
        if self.queue:
            self.playbin.set_state(Gst.State.PLAYING)
            self.playback_status = "Playing"
            self._emit_props({"PlaybackStatus": dbus.String(self.playback_status)})

    @dbus.service.method(IFACE_PLAYER, in_signature="", out_signature="")
    def Pause(self):
        self.playbin.set_state(Gst.State.PAUSED)
        self.playback_status = "Paused"
        self._emit_props({"PlaybackStatus": dbus.String(self.playback_status)})

    @dbus.service.method(IFACE_PLAYER, in_signature="", out_signature="")
    def PlayPause(self):
        if self.playback_status == "Playing":
            self.Pause()
        else:
            self.Play()

    @dbus.service.method(IFACE_PLAYER, in_signature="", out_signature="")
    def Stop(self):
        self.playbin.set_state(Gst.State.NULL)
        self.playback_status = "Stopped"
        self._seek_hint_us = 0
        self._seek_hint_ts = time.monotonic()
        self._emit_props({"PlaybackStatus": dbus.String(self.playback_status)})

    @dbus.service.method(IFACE_PLAYER, in_signature="", out_signature="")
    def Next(self):
        if 0 <= self.q_idx + 1 < len(self.queue):
            self.q_idx += 1
            self._load_item(self.queue[self.q_idx])

    @dbus.service.method(IFACE_PLAYER, in_signature="", out_signature="")
    def Previous(self):
        if self._current_pos_us() > 3_000_000 or self.q_idx <= 0:
            self._seek_to_us(0)
        else:
            self.q_idx -= 1
            self._load_item(self.queue[self.q_idx])

    @dbus.service.method(IFACE_PLAYER, in_signature="x", out_signature="")
    def Seek(self, offset_us):
        self._seek_to_us(self._current_pos_us() + int(offset_us))

    @dbus.service.method(IFACE_PLAYER, in_signature="ox", out_signature="")
    def SetPosition(self, _track_id, position_us):
        self._seek_to_us(int(position_us))

    @dbus.service.method(IFACE_PLAYER, in_signature="s", out_signature="")
    def OpenUri(self, uri):
        s = str(uri)
        title = Path(urllib.parse.unquote(urllib.parse.urlparse(s).path)).stem or "Track"
        self.LoadTrack(s, title, "Local File" if s.startswith("file://") else "Stream", "", s, 0.0, "")

    @dbus.service.signal(IFACE_PLAYER, signature="x")
    def Seeked(self, position_us):
        pass

    # --- org.freedesktop.DBus.Properties ---
    def _root_props(self) -> dict:
        return {
            "CanQuit": dbus.Boolean(True),
            "CanRaise": dbus.Boolean(False),
            "HasTrackList": dbus.Boolean(False),
            "Identity": dbus.String("Tyme Music"),
            "SupportedUriSchemes": dbus.Array(["file", "http", "https"], signature="s"),
            "SupportedMimeTypes": dbus.Array(["audio/mpeg", "audio/flac", "audio/ogg", "audio/mp4", "audio/webm"], signature="s"),
        }

    def _player_props(self) -> dict:
        return {
            "PlaybackStatus": dbus.String(self.playback_status),
            "LoopStatus": dbus.String("None"),
            "Rate": dbus.Double(1.0),
            "Shuffle": dbus.Boolean(False),
            "Metadata": self._build_metadata(),
            "Volume": dbus.Double(self.volume),
            "Position": dbus.Int64(self._current_pos_us()),
            "MinimumRate": dbus.Double(1.0),
            "MaximumRate": dbus.Double(1.0),
            "CanGoNext": dbus.Boolean(True),
            "CanGoPrevious": dbus.Boolean(True),
            "CanPlay": dbus.Boolean(True),
            "CanPause": dbus.Boolean(True),
            "CanSeek": dbus.Boolean(True),
            "CanControl": dbus.Boolean(True),
        }

    @dbus.service.method(IFACE_PROPS, in_signature="ss", out_signature="v")
    def Get(self, interface_name, property_name):
        if interface_name == IFACE_ROOT:
            return self._root_props()[property_name]
        if interface_name == IFACE_PLAYER:
            return self._player_props()[property_name]
        raise dbus.exceptions.DBusException(f"Unknown interface {interface_name}")

    @dbus.service.method(IFACE_PROPS, in_signature="s", out_signature="a{sv}")
    def GetAll(self, interface_name):
        if interface_name == IFACE_ROOT:
            return self._root_props()
        if interface_name == IFACE_PLAYER:
            return self._player_props()
        return {}

    @dbus.service.method(IFACE_PROPS, in_signature="ssv", out_signature="")
    def Set(self, interface_name, property_name, value):
        if interface_name == IFACE_PLAYER and property_name == "Volume":
            self.volume = max(0.0, min(1.5, float(value)))
            self.playbin.set_property("volume", self.volume)
            self._emit_props({"Volume": dbus.Double(self.volume)})

    @dbus.service.signal(IFACE_PROPS, signature="sa{sv}as")
    def PropertiesChanged(self, interface_name, changed_properties, invalidated_properties):
        pass


def main() -> int:
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    if bus.name_has_owner(BUS_NAME):
        return 0
    loop = GLib.MainLoop()
    player = TymeMprisPlayer(bus, loop)
    signal.signal(signal.SIGTERM, lambda *_: player.Quit())
    signal.signal(signal.SIGINT, lambda *_: player.Quit())
    loop.run()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
