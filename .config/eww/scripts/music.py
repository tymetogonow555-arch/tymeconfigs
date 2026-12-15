#!/usr/bin/env python3
"""Universal MPRIS2 music controller + live multi-source search + headless playback for Eww."""

import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time
import urllib.parse
import urllib.request

import dbus

STATE_PLAYER = Path("/tmp/tyme_active_player")
SEARCH_FILE = Path("/tmp/tyme_music_search.json")
COVER_DIR = Path("/tmp/tyme_covers")
COVER_DIR.mkdir(parents=True, exist_ok=True)

TYME_DAEMON = Path("/home/tyme/.config/eww/scripts/tyme_player.py")
TYME_BUS = "org.mpris.MediaPlayer2.tyme"
TYME_PATH = "/org/mpris/MediaPlayer2"
TYME_IFACE = "org.tyme.MusicPlayer"
YT_VR_UA = (
    "com.google.android.apps.youtube.vr.oculus/1.60.19 "
    "(Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip"
)


def run(cmd: list[str], timeout: float = 1.5) -> str:
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, check=False)
        return res.stdout.strip()
    except Exception:
        return ""


def list_players() -> list[str]:
    out = run(["playerctl", "-l"])
    return [line.strip() for line in out.splitlines() if line.strip()]


def pick_player(players: list[str]) -> str | None:
    if not players:
        return None
    saved = STATE_PLAYER.read_text().strip() if STATE_PLAYER.exists() else ""
    statuses = {p: run(["playerctl", "-p", p, "status"]) for p in players}

    # If a player is actively Playing, prefer saved if it's Playing, otherwise switch to Playing one
    if saved in players and statuses.get(saved) == "Playing":
        return saved
    for p in players:
        if statuses.get(p) == "Playing":
            STATE_PLAYER.write_text(p)
            return p
    if saved in players:
        return saved
    for p in players:
        if statuses.get(p) == "Paused":
            return p
    return players[0]


def badge_for(player: str, url: str, title: str) -> str:
    pl = player.lower()
    ul = url.lower()
    tl = title.lower()

    if "spotify" in pl or "open.spotify.com" in ul:
        return " SPOTIFY"
    if "music.youtube.com" in ul or "youtube music" in tl:
        return "󰗃 YT MUSIC"
    if "soundcloud" in ul:
        return "󰓀 SOUNDCLOUD"
    if "youtube.com" in ul or "youtu.be" in ul:
        return "󰗃 YOUTUBE"
    if pl == "tyme" or pl.startswith("tyme."):
        return "󰎈 TYME"
    if "vlc" in pl:
        return "󰕼 VLC"
    if "mpv" in pl:
        return " MPV"
    if "firefox" in pl or "zen" in pl or "librewolf" in pl:
        return "󰈹 FIREFOX"
    if "chrome" in pl or "chromium" in pl or "brave" in pl:
        return " BROWSER"
    if "gnome" in pl or "music" in pl:
        return "󰎈 MUSIC"
    if "rhythmbox" in pl:
        return "󰎈 RHYTHMBOX"
    if "amberol" in pl:
        return "󰎈 AMBEROL"
    if "elisa" in pl:
        return "󰎈 ELISA"
    if "strawberry" in pl or "clementine" in pl:
        return "󰎈 STRAWBERRY"
    if "cider" in pl:
        return "󰎈 CIDER"
    short = re.sub(r"\.instance.*$", "", player).upper()[:12]
    return f"󰎆 {short}"


def fmt_time(sec: float) -> str:
    if sec <= 0:
        return "0:00"
    s = int(sec)
    m, s = divmod(s, 60)
    h, m = divmod(m, 60)
    return f"{h}:{m:02d}:{s:02d}" if h else f"{m}:{s:02d}"


def cache_art(url: str) -> str:
    if not url:
        return ""
    if url.startswith("file://"):
        p = urllib.parse.unquote(url[7:])
        return p if os.path.exists(p) else ""
    if url.startswith("http"):
        h = hashlib.md5(url.encode("utf-8")).hexdigest()[:16]
        dst = COVER_DIR / f"{h}.jpg"
        if not dst.exists() or dst.stat().st_size == 0:
            try:
                req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
                with urllib.request.urlopen(req, timeout=2.5) as resp:
                    data = resp.read()
                if data:
                    dst.write_bytes(data)
            except Exception:
                return ""
        return str(dst) if dst.exists() else ""
    return ""


def get_info() -> dict:
    players = list_players()
    p = pick_player(players)
    if not p:
        return {
            "player_id": "",
            "badge": "󰎆 ANY PLAYER",
            "players_count": 0,
            "title": "Nothing Playing",
            "artist": "Play any app or search a song",
            "status": "",
            "playing": False,
            "art": "",
            "progress": 0,
            "pos_s": 0,
            "dur_s": 0,
            "pos_str": "0:00",
            "dur_str": "0:00",
        }

    fmt = "{{title}}\t{{artist}}\t{{status}}\t{{mpris:artUrl}}\t{{xesam:url}}\t{{position}}\t{{mpris:length}}"
    raw = run(["playerctl", "-p", p, "metadata", "--format", fmt])
    parts = (raw + "\t" * 7).split("\t")[:7]
    title, artist, status, art_url, xurl, pos_us, len_us = parts

    title = re.sub(r"\s*-\s*YouTube Music$", "", title)
    title = re.sub(r"\s*-\s*YouTube$", "", title)
    title = title.strip() or "Unknown Track"
    artist = artist.strip() or re.sub(r"\.instance.*$", "", p).capitalize()

    try:
        pos_s = max(0.0, float(pos_us) / 1_000_000.0)
    except Exception:
        pos_s = 0.0
    try:
        dur_s = max(0.0, float(len_us) / 1_000_000.0)
    except Exception:
        dur_s = 0.0
    if dur_s > 0:
        pos_s = min(pos_s, dur_s)
    progress = int(max(0, min(100, (pos_s / dur_s) * 100))) if dur_s > 0 else 0

    return {
        "player_id": p,
        "badge": badge_for(p, xurl, title),
        "players_count": len(players),
        "title": title,
        "artist": artist,
        "status": "" if status == "Playing" else "",
        "playing": status == "Playing",
        "art": cache_art(art_url),
        "progress": progress,
        "pos_s": round(pos_s, 1),
        "dur_s": round(dur_s, 1),
        "pos_str": fmt_time(pos_s),
        "dur_str": fmt_time(dur_s),
    }


def push_eww_info() -> None:
    subprocess.run(
        ["eww", "update", f"music_info={json.dumps(get_info())}"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )


def cycle_player() -> None:
    players = list_players()
    if not players:
        return
    cur = pick_player(players)
    idx = players.index(cur) if cur in players else -1
    nxt = players[(idx + 1) % len(players)]
    STATE_PLAYER.write_text(nxt)


def open_player() -> None:
    players = list_players()
    p = pick_player(players)
    if p:
        pl = p.lower()
        cls_map = {
            "spotify": "Spotify",
            "vlc": "vlc",
            "mpv": "mpv",
            "firefox": "firefox",
            "gnome": "org.gnome.Music",
            "amberol": "Amberol",
        }
        for key, cls in cls_map.items():
            if key in pl:
                out = run(["hyprctl", "clients", "-j"])
                if cls.lower() in out.lower():
                    subprocess.run(
                        ["hyprctl", "dispatch", "focuswindow", f"class:^(?i).*{key}.*$"],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        check=False,
                    )
                    return
    # Never open Google Chrome: toggle Eww built-in search drawer instead
    cur = run(["eww", "get", "music_search_open"]).lower() == "true"
    subprocess.run(
        ["eww", "update", f"music_search_open={'false' if cur else 'true'}"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )


def search_local(query: str) -> list[dict]:
    music_dir = Path.home() / "Music"
    if not music_dir.is_dir():
        return []
    q = query.lower()
    exts = {".mp3", ".flac", ".ogg", ".opus", ".wav", ".m4a", ".aac"}
    hits = []
    for p in music_dir.rglob("*"):
        if p.is_file() and p.suffix.lower() in exts and q in p.name.lower():
            hits.append({
                "title": p.stem[:34],
                "artist": "Local File",
                "duration": "",
                "source": "local",
                "target": str(p),
            })
            if len(hits) >= 2:
                break
    return hits


def search_youtube(query: str) -> list[dict]:
    q = urllib.parse.quote_plus(query)
    url = f"https://www.youtube.com/results?search_query={q}"
    req = urllib.request.Request(
        url,
        headers={"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36"},
    )
    try:
        html = urllib.request.urlopen(req, timeout=4.0).read().decode("utf-8", "ignore")
    except Exception:
        return []
    m = re.search(r"var ytInitialData = (\{.*?\});</script>", html)
    if not m:
        return []
    try:
        data = json.loads(m.group(1))
    except Exception:
        return []

    results = []

    def walk(obj):
        if len(results) >= 6:
            return
        if isinstance(obj, dict):
            vr = obj.get("videoRenderer")
            if isinstance(vr, dict) and vr.get("videoId"):
                vid = vr["videoId"]
                t_runs = vr.get("title", {}).get("runs", [])
                title = "".join(r.get("text", "") for r in t_runs).strip()
                a_runs = vr.get("ownerText", {}).get("runs", [])
                artist = "".join(r.get("text", "") for r in a_runs).strip() or "YouTube Music"
                dur = vr.get("lengthText", {}).get("simpleText", "")
                if title:
                    results.append({
                        "title": title[:38],
                        "artist": artist[:24],
                        "duration": dur,
                        "source": "ytm",
                        "target": f"https://music.youtube.com/watch?v={vid}",
                    })
                return
            for v in obj.values():
                walk(v)
        elif isinstance(obj, list):
            for item in obj:
                walk(item)

    walk(data)
    return results


def do_search(query: str) -> list[dict]:
    query = query.strip()
    if not query:
        SEARCH_FILE.write_text("[]")
        return []
    results = search_local(query) + search_youtube(query)
    results = results[:5]
    SEARCH_FILE.write_text(json.dumps(results))
    return results


def extract_video_id(url: str) -> str:
    parsed = urllib.parse.urlparse(url)
    qs = urllib.parse.parse_qs(parsed.query)
    if "v" in qs and qs["v"]:
        return qs["v"][0]
    if "youtu.be" in parsed.netloc:
        return parsed.path.strip("/").split("/")[0]
    m = re.search(r"([A-Za-z0-9_-]{11})", url)
    return m.group(1) if m else ""


def resolve_youtube(target: str) -> tuple[str, str, str, str, str, float, str] | None:
    vid = extract_video_id(target)
    if not vid:
        return None
    body = json.dumps({
        "videoId": vid,
        "context": {"client": {"clientName": "ANDROID_VR", "clientVersion": "1.60.19"}},
    }).encode()
    req = urllib.request.Request(
        "https://www.youtube.com/youtubei/v1/player?prettyPrint=false",
        data=body,
        headers={"Content-Type": "application/json", "User-Agent": YT_VR_UA},
    )
    try:
        resp = json.loads(urllib.request.urlopen(req, timeout=6.0).read().decode("utf-8", "ignore"))
    except Exception:
        return None

    sd = resp.get("streamingData", {})
    fmts = [
        f for f in sd.get("adaptiveFormats", [])
        if f.get("mimeType", "").startswith("audio/") and f.get("url")
    ]
    if not fmts:
        return None
    # Prefer opus/webm or high-bitrate audio
    fmts.sort(key=lambda f: ("opus" in f.get("mimeType", ""), int(f.get("bitrate", 0) or 0)), reverse=True)
    stream_url = fmts[0]["url"]

    vd = resp.get("videoDetails", {})
    title = vd.get("title") or "YouTube Music"
    artist = vd.get("author") or "YouTube Music"
    dur_s = float(vd.get("lengthSeconds") or 0.0)
    thumbs = vd.get("thumbnail", {}).get("thumbnails", [])
    art_url = thumbs[-1].get("url", "") if thumbs else f"https://i.ytimg.com/vi/{vid}/hqdefault.jpg"
    page_url = f"https://music.youtube.com/watch?v={vid}"
    return (stream_url, title, artist, art_url, page_url, dur_s, YT_VR_UA)


def ensure_tyme_player() -> dbus.Interface | None:
    bus = dbus.SessionBus()
    if not bus.name_has_owner(TYME_BUS):
        subprocess.Popen(
            [sys.executable, str(TYME_DAEMON)],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        deadline = time.monotonic() + 3.0
        while time.monotonic() < deadline:
            if bus.name_has_owner(TYME_BUS):
                break
            time.sleep(0.05)
    if not bus.name_has_owner(TYME_BUS):
        return None
    obj = bus.get_object(TYME_BUS, TYME_PATH)
    return dbus.Interface(obj, TYME_IFACE)


def play_in_tyme(src: str, target: str, meta: dict | None = None) -> None:
    if not target:
        return
    if src == "local":
        p = Path(target).expanduser().resolve()
        if not p.exists():
            return
        stream_uri = p.as_uri()
        title = (meta or {}).get("title") or p.stem
        artist = (meta or {}).get("artist") or "Local File"
        art_url = ""
        page_url = stream_uri
        dur_s = 0.0
        ua = ""
    else:
        resolved = resolve_youtube(target)
        if not resolved:
            return
        stream_uri, title, artist, art_url, page_url, dur_s, ua = resolved
        if meta:
            title = meta.get("title") or title
            artist = meta.get("artist") or artist

    iface = ensure_tyme_player()
    if iface is None:
        return
    iface.LoadTrack(stream_uri, title, artist, art_url, page_url, float(dur_s), ua)
    STATE_PLAYER.write_text("tyme")
    time.sleep(0.1)
    push_eww_info()


def play_result(idx_str: str) -> None:
    if not SEARCH_FILE.exists():
        return
    try:
        items = json.loads(SEARCH_FILE.read_text())
        item = items[int(idx_str)]
    except Exception:
        return
    play_in_tyme(item.get("source", "ytm"), item.get("target", ""), item)


def open_search_in(service: str, query: str) -> None:
    q = query.strip()
    if not q:
        return
    if service == "spotify" and subprocess.run(["which", "spotify"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0:
        subprocess.Popen(["spotify", f"spotify:search:{q}"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        return
    # Never open Google Chrome: search inside Eww instead
    res = do_search(q)
    subprocess.run(
        ["eww", "update", f"music_results={json.dumps(res)}", "music_searching=false"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )


def seek_delta(delta_s: float) -> None:
    p = pick_player(list_players())
    if not p:
        return
    if delta_s >= 0:
        arg = f"{delta_s:g}+"
    else:
        arg = f"{abs(delta_s):g}-"
    subprocess.run(["playerctl", "-p", p, "position", arg], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    push_eww_info()


def set_position(pos_s: float) -> None:
    p = pick_player(list_players())
    if not p:
        return
    subprocess.run(["playerctl", "-p", p, "position", f"{max(0.0, pos_s):.2f}"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)


def main() -> int:
    if len(sys.argv) < 2:
        return 1
    cmd = sys.argv[1]

    if cmd == "info":
        print(json.dumps(get_info()))
    elif cmd == "cycle":
        cycle_player()
        push_eww_info()
    elif cmd in ("toggle", "play-pause"):
        p = pick_player(list_players())
        if p:
            subprocess.run(["playerctl", "-p", p, "play-pause"], check=False)
            push_eww_info()
    elif cmd == "next":
        p = pick_player(list_players())
        if p:
            subprocess.run(["playerctl", "-p", p, "next"], check=False)
            push_eww_info()
    elif cmd == "prev":
        p = pick_player(list_players())
        if p:
            subprocess.run(["playerctl", "-p", p, "previous"], check=False)
            push_eww_info()
    elif cmd == "seek":
        try:
            delta = float(sys.argv[2]) if len(sys.argv) > 2 else 5.0
        except ValueError:
            delta = 5.0
        seek_delta(delta)
    elif cmd == "set-pos":
        try:
            pos = float(sys.argv[2]) if len(sys.argv) > 2 else 0.0
        except ValueError:
            pos = 0.0
        set_position(pos)
    elif cmd == "open":
        open_player()
    elif cmd == "search":
        q = " ".join(sys.argv[2:])
        res = do_search(q)
        subprocess.run(
            ["eww", "update", f"music_results={json.dumps(res)}", "music_searching=false"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False,
        )
    elif cmd == "results":
        print(SEARCH_FILE.read_text() if SEARCH_FILE.exists() else "[]")
    elif cmd == "play-result":
        play_result(sys.argv[2] if len(sys.argv) > 2 else "0")
    elif cmd == "play-url":
        src = sys.argv[2] if len(sys.argv) > 2 else "ytm"
        target = sys.argv[3] if len(sys.argv) > 3 else ""
        meta = None
        if SEARCH_FILE.exists():
            try:
                for it in json.loads(SEARCH_FILE.read_text()):
                    if it.get("target") == target:
                        meta = it
                        break
            except Exception:
                pass
        play_in_tyme(src, target, meta)
    elif cmd == "open-in":
        svc = sys.argv[2] if len(sys.argv) > 2 else "ytm"
        q = " ".join(sys.argv[3:])
        open_search_in(svc, q)
    elif cmd in ("title", "artist", "status", "art"):
        info = get_info()
        print(info[cmd])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
