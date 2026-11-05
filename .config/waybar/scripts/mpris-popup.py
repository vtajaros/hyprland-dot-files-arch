#!/usr/bin/env python3
"""
Standalone GTK3 MPRIS Media Player Popup for Waybar
Theme: Sumi Ink & Washi Parchment (#161618 charcoal, #c4bca6 parchment, #85867c sage)
Toggles open/closed when invoked from Waybar MPRIS pill.
Features:
- 148x148 Album Art / Video Thumbnail card with 10px rounded corners and subtle inner border
- True 60 FPS pixel-level PangoCairo marquee with smooth edge fade gradients
- Background playerctl polling thread (zero subprocess stutter on the 60 FPS UI thread)
- Smart player prioritization (Playing over Paused) + interactive player switcher
- Automatic local video frame thumbnail extraction via ffmpeg (for mpv / VLC local files)
- Robust PID verification and startup grace period preventing false auto-close
"""
import base64
import hashlib
import json
import math
import os
import re
import signal
import socket
import subprocess
import sys
import threading
import time
import urllib.parse
import urllib.request

import gi
gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GdkPixbuf", "2.0")
gi.require_version("Pango", "1.0")
gi.require_version("PangoCairo", "1.0")
from gi.repository import Gdk, GdkPixbuf, Gio, GLib, Gtk, Pango, PangoCairo
import cairo

PID_FILE = f"/run/user/{os.getuid()}/waybar-mpris-popup.pid"
CACHE_DIR = "/tmp/waybar-mpris-art-cache"
LOG_FILE = "/tmp/mpris-popup-error.log"
UA = "Mozilla/5.0 (X11; Linux x86_64; rv:130.0) Gecko/20100101 Firefox/130.0"
ART_SIZE = 148
WIN_WIDTH = 465
WIN_HEIGHT = 225

LOCAL_MEDIA_EXTS = (
    ".mp4", ".mkv", ".webm", ".avi", ".mov", ".m4v", ".flv", ".wmv",
    ".mp3", ".flac", ".ogg", ".opus", ".m4a", ".wav",
)
_duration_cache = {}


def log_error(msg):
    try:
        with open(LOG_FILE, "a", encoding="utf-8") as f:
            f.write(f"[{time.strftime('%Y-%m-%d %H:%M:%S')}] {msg}\n")
    except Exception:
        pass


def uncaught_exception_handler(exctype, value, tb):
    import traceback
    err_str = "".join(traceback.format_exception(exctype, value, tb))
    log_error(f"Uncaught exception:\n{err_str}")
    sys.__excepthook__(exctype, value, tb)


sys.excepthook = uncaught_exception_handler


def is_mpris_popup_proc(pid):
    try:
        if pid <= 0 or pid == os.getpid():
            return False
        cmdline_path = f"/proc/{pid}/cmdline"
        if not os.path.exists(cmdline_path):
            return False
        with open(cmdline_path, "rb") as f:
            cmd = f.read().decode("utf-8", "ignore")
            return "mpris-popup.py" in cmd
    except Exception:
        return False


def toggle_existing():
    if os.path.exists(PID_FILE):
        try:
            with open(PID_FILE, "r", encoding="utf-8") as f:
                content = f.read().strip()
            if content.isdigit():
                old_pid = int(content)
                if is_mpris_popup_proc(old_pid):
                    try:
                        os.kill(old_pid, signal.SIGTERM)
                    except OSError:
                        pass
                    try:
                        os.remove(PID_FILE)
                    except OSError:
                        pass
                    sys.exit(0)
            # Stale PID file or recycled PID belonging to another program
            try:
                os.remove(PID_FILE)
            except OSError:
                pass
        except Exception as e:
            log_error(f"toggle_existing error: {e}")
            try:
                os.remove(PID_FILE)
            except OSError:
                pass


def format_time(seconds):
    if seconds is None or seconds < 0:
        return "--:--"
    seconds = int(seconds)
    hours = seconds // 3600
    minutes = (seconds % 3600) // 60
    secs = seconds % 60
    if hours > 0:
        return f"{hours}:{minutes:02d}:{secs:02d}"
    return f"{minutes:02d}:{secs:02d}"


def get_player_icon(raw_name):
    lower = (raw_name or "").lower()
    if "firefox" in lower or "plasma-browser-integration" in lower:
        return "󰈹"
    elif "spotify" in lower:
        return "󰓇"
    elif "mpv" in lower:
        return "󰐹"
    elif "vlc" in lower:
        return "󰕼"
    elif "brave" in lower:
        return "󰖟"
    elif "chrome" in lower or "chromium" in lower:
        return "󰊯"
    return "󰎆"


def format_player_name(raw_name):
    if not raw_name:
        return "No Player"
    base = raw_name.split(".")[0].lower()
    if base == "plasma-browser-integration":
        return "Firefox"
    if base == "vlc":
        return "VLC"
    elif base == "mpv":
        return "mpv"
    return base.capitalize()


def _safe_int(val, divisor=1):
    try:
        if val is None:
            return 0
        s = str(val).strip()
        if not s or s.lower() in ("none", "null", "nan"):
            return 0
        return int(float(s)) // divisor
    except Exception:
        return 0


def _safe_float(val):
    try:
        if val is None:
            return 0.0
        s = str(val).strip()
        if not s or s.lower() in ("none", "null", "nan"):
            return 0.0
        return float(s)
    except Exception:
        return 0.0


def load_and_crop_pixbuf(path, target_size=ART_SIZE):
    try:
        pb = GdkPixbuf.Pixbuf.new_from_file(path)
        pw = pb.get_width()
        ph = pb.get_height()
        if pw <= 0 or ph <= 0:
            return None
        scale = max(target_size / pw, target_size / ph)
        new_w = max(1, int(pw * scale))
        new_h = max(1, int(ph * scale))
        scaled = pb.scale_simple(new_w, new_h, GdkPixbuf.InterpType.BILINEAR)
        crop_x = max(0, (new_w - target_size) // 2)
        crop_y = max(0, (new_h - target_size) // 2)
        return scaled.new_subpixbuf(crop_x, crop_y, target_size, target_size)
    except Exception as e:
        log_error(f"load_and_crop_pixbuf error on {path}: {e}")
        return None


def _pixbuf_from_bytes(raw):
    try:
        loader = GdkPixbuf.PixbufLoader()
        loader.write(raw)
        loader.close()
        return loader.get_pixbuf()
    except Exception:
        return None


def _convert_with_tools(raw):
    """ffmpeg/magick fallback when no GdkPixbuf loader handles the format."""
    cmds = [
        ["ffmpeg", "-loglevel", "error", "-i", "pipe:0", "-frames:v", "1", "-f", "image2pipe", "-vcodec", "png", "pipe:1"],
        ["magick", "-", "png:-"],
    ]
    for cmd in cmds:
        try:
            r = subprocess.run(cmd, input=raw, capture_output=True, timeout=5)
            if r.returncode == 0 and r.stdout:
                pb = _pixbuf_from_bytes(r.stdout)
                if pb:
                    return pb
        except Exception:
            continue
    return None


def _decode_image(raw):
    return _pixbuf_from_bytes(raw) or _convert_with_tools(raw)


def _fetch(url, timeout=4):
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "*/*"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def _cache_path(key):
    os.makedirs(CACHE_DIR, exist_ok=True)
    return os.path.join(CACHE_DIR, hashlib.sha1(key.encode("utf-8")).hexdigest() + ".png")


def _store_png(key, pixbuf):
    path = _cache_path(key)
    try:
        pixbuf.savev(path, "png", [], [])
        return path
    except Exception:
        return None


def _local_path_from_url(url_or_path):
    if not url_or_path:
        return None
    if url_or_path.startswith("file://"):
        return urllib.parse.unquote(urllib.parse.urlparse(url_or_path).path)
    if url_or_path.startswith("/") and os.path.exists(url_or_path):
        return url_or_path
    return None


def probe_local_duration(page_url):
    local_path = _local_path_from_url(page_url)
    if not local_path or not os.path.exists(local_path):
        return 0
    if local_path in _duration_cache:
        return _duration_cache[local_path]
    try:
        r = subprocess.run(
            [
                "ffprobe", "-v", "error",
                "-show_entries", "format=duration",
                "-of", "default=noprint_wrappers=1:nokey=1",
                local_path,
            ],
            capture_output=True,
            text=True,
            timeout=1.5,
        )
        if r.returncode == 0 and r.stdout.strip():
            dur = int(float(r.stdout.strip()))
            _duration_cache[local_path] = dur
            return dur
    except Exception:
        pass
    _duration_cache[local_path] = 0
    return 0


def extract_local_media_art(local_path):
    """Extract embedded cover art or a 300x300 cropped video frame at 5s (fallback 1s/0s) via ffmpeg."""
    if not local_path or not os.path.exists(local_path):
        return None, None
    try:
        mtime = int(os.path.getmtime(local_path))
    except OSError:
        mtime = 0
    key = f"localvideo:{local_path}:{mtime}"
    out_png = _cache_path(key)
    if os.path.exists(out_png) and os.path.getsize(out_png) > 0:
        return out_png, f"ffmpeg local frame '{os.path.basename(local_path)}' (cached)"

    os.makedirs(CACHE_DIR, exist_ok=True)
    vf = "scale=300:300:force_original_aspect_ratio=increase,crop=300:300"

    for seek_ts in ("00:00:05", "00:00:01", "00:00:00"):
        try:
            cmd = [
                "ffmpeg", "-y", "-loglevel", "error",
                "-ss", seek_ts,
                "-i", local_path,
                "-frames:v", "1",
                "-vf", vf,
                out_png,
            ]
            r = subprocess.run(cmd, capture_output=True, timeout=5)
            if r.returncode == 0 and os.path.exists(out_png) and os.path.getsize(out_png) > 0:
                return out_png, f"ffmpeg local frame ({seek_ts}) '{os.path.basename(local_path)}'"
        except Exception:
            continue
    return None, None


YT_RE = re.compile(r"(?:youtube\.com/(?:watch\?(?:[^#]*&)?v=|shorts/|embed/)|youtu\.be/)([\w-]{11})")


def extract_youtube_duration(page_url):
    """Fetch video duration for YouTube URLs via lightweight watch page scrape, falling back to yt-dlp."""
    if not page_url:
        return 0
    m = YT_RE.search(page_url)
    if not m:
        return 0
    vid = m.group(1)
    cache_key = f"yt_dur:{vid}"
    if cache_key in _duration_cache:
        return _duration_cache[cache_key]

    dur = 0
    # Fast path: Scrape watch page HTML for initial player duration data
    try:
        watch_url = f"https://www.youtube.com/watch?v={vid}"
        req = urllib.request.Request(
            watch_url,
            headers={
                "User-Agent": UA,
                "Accept-Language": "en-US,en;q=0.5",
            },
        )
        with urllib.request.urlopen(req, timeout=3.5) as resp:
            data = resp.read().decode("utf-8", errors="ignore")
            m_dur = re.search(r'"(?:approxDurationMs|lengthSeconds)":"?(\d+)"?', data)
            if m_dur:
                matched_str = m_dur.group(0)
                val = int(m_dur.group(1))
                dur = val // 1000 if "approxDuration" in matched_str else val
    except Exception as e:
        log_error(f"extract_youtube_duration scrape error for {vid}: {e}")

    # Fallback path: yt-dlp metadata query
    if dur <= 0:
        try:
            r = subprocess.run(
                ["yt-dlp", "--print", "duration", "--no-warnings", f"https://www.youtube.com/watch?v={vid}"],
                capture_output=True,
                text=True,
                timeout=4.5,
            )
            if r.returncode == 0 and r.stdout.strip().isdigit():
                dur = int(r.stdout.strip())
        except Exception as e:
            log_error(f"extract_youtube_duration yt-dlp error for {vid}: {e}")

    if dur > 0:
        _duration_cache[cache_key] = dur
        return dur
    return 0


def set_player_position(player_name, seconds):
    """Seek via native MPRIS2 SetPosition (absolute, microseconds); fall back to playerctl."""
    usec = int(max(0.0, float(seconds)) * 1_000_000)
    try:
        bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        dest = f"org.mpris.MediaPlayer2.{player_name}"
        track_id = "/org/mpris/MediaPlayer2/TrackList/NoTrack"
        try:
            reply = bus.call_sync(
                dest, "/org/mpris/MediaPlayer2", "org.freedesktop.DBus.Properties", "Get",
                GLib.Variant("(ss)", ("org.mpris.MediaPlayer2.Player", "Metadata")),
                GLib.VariantType("(v)"), Gio.DBusCallFlags.NONE, 500, None,
            )
            meta = reply.get_child_value(0).get_variant().unpack()
            tid = meta.get("mpris:trackid")
            if tid:
                track_id = str(tid)
        except Exception as e:
            log_error(f"set_player_position trackid lookup failed: {e}")
        bus.call_sync(
            dest, "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player", "SetPosition",
            GLib.Variant("(ox)", (track_id, usec)),
            None, Gio.DBusCallFlags.NONE, 1000, None,
        )
        return True
    except Exception as e:
        log_error(f"SetPosition failed for {player_name}: {e}; falling back to playerctl")
    try:
        subprocess.run(
            ["playerctl", "-p", player_name, "position", str(seconds)],
            capture_output=True, timeout=1,
        )
        return True
    except Exception as e:
        log_error(f"playerctl seek fallback error: {e}")
    return False


def query_player_position(player_name):
    """Synchronously fetch accurate player position in seconds via direct D-Bus query or playerctl."""
    if not player_name:
        return 0.0
    # 1. Fast direct D-Bus query via Gio (~1ms)
    try:
        bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        dest = f"org.mpris.MediaPlayer2.{player_name}"
        reply = bus.call_sync(
            dest,
            "/org/mpris/MediaPlayer2",
            "org.freedesktop.DBus.Properties",
            "Get",
            GLib.Variant("(ss)", ("org.mpris.MediaPlayer2.Player", "Position")),
            GLib.VariantType("(v)"),
            Gio.DBusCallFlags.NONE,
            400,
            None,
        )
        if reply:
            var = reply.get_child_value(0).get_variant()
            usec = var.get_int64()
            if usec > 0:
                return usec / 1000000.0
    except Exception:
        pass

    # 2. playerctl position query fallback
    try:
        r = subprocess.run(
            ["playerctl", "-p", player_name, "position"],
            capture_output=True,
            text=True,
            timeout=0.8,
        )
        if r.returncode == 0 and r.stdout.strip():
            val = float(r.stdout.strip())
            if val > 0:
                return val
    except Exception:
        pass
    return 0.0


def resolve_art(art_url, page_url, artist, title, album):
    """Returns (cached_png_path, source_description) or (None, None). Runs in a worker thread."""
    # 1. mpris:artUrl (file://, data:, http(s)://)
    if art_url:
        try:
            if art_url.startswith("file:"):
                path = urllib.parse.unquote(urllib.parse.urlparse(art_url).path)
                if os.path.exists(path):
                    with open(path, "rb") as f:
                        pb = _decode_image(f.read())
                    if pb:
                        return _store_png("file:" + path, pb), f"mpris:artUrl file://{path}"
            elif art_url.startswith("data:image"):
                key = "data:" + hashlib.sha1(art_url.encode()).hexdigest()
                if os.path.exists(_cache_path(key)):
                    return _cache_path(key), "mpris:artUrl data: (cached)"
                payload = art_url.split(",", 1)[1]
                raw = base64.b64decode(urllib.parse.unquote(payload))
                pb = _decode_image(raw)
                if pb:
                    return _store_png(key, pb), "mpris:artUrl data:"
            elif art_url.startswith(("http://", "https://")):
                key = "url:" + art_url
                if os.path.exists(_cache_path(key)):
                    return _cache_path(key), f"mpris:artUrl {art_url} (cached)"
                pb = _decode_image(_fetch(art_url))
                if pb:
                    return _store_png(key, pb), f"mpris:artUrl {art_url}"
        except Exception as e:
            log_error(f"resolve_art error on art_url {art_url}: {e}")

    # 2. Local video / audio file in mpv or VLC -> extract thumbnail frame via ffmpeg
    local_path = _local_path_from_url(page_url)
    if local_path and local_path.lower().endswith(LOCAL_MEDIA_EXTS):
        out_png, desc = extract_local_media_art(local_path)
        if out_png:
            return out_png, desc

    # 3. YouTube thumbnail from xesam:url
    m = YT_RE.search(page_url or "")
    if m:
        vid = m.group(1)
        key = "yt:" + vid
        if os.path.exists(_cache_path(key)):
            return _cache_path(key), f"youtube thumbnail {vid} (cached)"
        try:
            pb = _decode_image(_fetch(f"https://i.ytimg.com/vi/{vid}/hqdefault.jpg"))
            if pb:
                return _store_png(key, pb), f"youtube thumbnail {vid}"
        except Exception as e:
            log_error(f"resolve_art YouTube thumbnail error: {e}")

    # 4. iTunes Search fallback
    subject = album or title
    if artist and subject:
        term = f"{artist} {subject}".strip()
        key = "itunes:" + term.lower()
        if os.path.exists(_cache_path(key)):
            return _cache_path(key), f"itunes '{term}' (cached)"
        try:
            api = "https://itunes.apple.com/search?" + urllib.parse.urlencode(
                {"term": term, "entity": "song", "limit": 1})
            res = json.loads(_fetch(api, timeout=2).decode("utf-8", "replace"))
            if res.get("results"):
                art = res["results"][0].get("artworkUrl100", "")
                art = art.replace("100x100bb", "300x300bb")
                if art:
                    pb = _decode_image(_fetch(art, timeout=3))
                    if pb:
                        return _store_png(key, pb), f"itunes '{term}' -> {art}"
        except Exception as e:
            log_error(f"resolve_art iTunes search error: {e}")
    return None, None


class Marquee(Gtk.DrawingArea):
    """True 60 FPS pixel-level PangoCairo marquee with smooth left/right edge fade gradients."""
    GAP = 48
    SPEED_PX_PER_FRAME = 0.95  # ~57 px/sec at 60 FPS
    FADE_PX = 16.0

    def __init__(self, css_class, color_rgb=None, font_desc="JetBrainsMono Nerd Font Bold 10.5"):
        super().__init__()
        self.get_style_context().add_class(css_class)
        self.text = ""
        self.playing = False
        self.offset = 0.0
        self.color_rgb = color_rgb
        self.font_desc = Pango.FontDescription(font_desc)
        self._cached_layout = None
        self._cached_text_w = 0
        self._cached_text_h = 20
        self.set_hexpand(True)
        self.connect("draw", self.on_draw)
        GLib.timeout_add(16, self.tick)

    def _ensure_layout(self):
        if self._cached_layout is None:
            lay = self.create_pango_layout(self.text)
            lay.set_font_description(self.font_desc)
            w, h = lay.get_pixel_size()
            self._cached_layout = lay
            self._cached_text_w = w
            self._cached_text_h = max(18, h)
        return self._cached_layout

    def do_get_preferred_width(self):
        return (40, 40)

    def do_get_preferred_height(self):
        self._ensure_layout()
        return (self._cached_text_h + 2, self._cached_text_h + 2)

    def set_text(self, text):
        text = text or ""
        if text != self.text:
            self.text = text
            self.offset = 0.0
            self._cached_layout = None
            self.queue_draw()

    def set_playing(self, playing):
        if playing != self.playing:
            self.playing = playing
            if not playing:
                self.offset = 0.0
            self.queue_draw()

    def overflows(self):
        w = self.get_allocated_width()
        self._ensure_layout()
        return w > 1 and self._cached_text_w > w

    def tick(self):
        if self.playing and self.overflows():
            period = self._cached_text_w + self.GAP
            self.offset = (self.offset + self.SPEED_PX_PER_FRAME) % period
            self.queue_draw()
        return True

    def on_draw(self, widget, cr):
        w = self.get_allocated_width()
        h = self.get_allocated_height()
        lay = self._ensure_layout()
        tw = self._cached_text_w
        th = self._cached_text_h
        y = max(0.0, (h - th) / 2.0)
        if self.color_rgb is not None:
            r, g, b = self.color_rgb
        else:
            col = self.get_style_context().get_color(Gtk.StateFlags.NORMAL)
            r, g, b = col.red, col.green, col.blue

        if self.overflows() and self.playing:
            cr.save()
            cr.rectangle(0, 0, w, h)
            cr.clip()

            cr.push_group()
            cr.set_source_rgb(r, g, b)
            x = -self.offset
            cr.move_to(x, y)
            PangoCairo.show_layout(cr, lay)
            cr.move_to(x + tw + self.GAP, y)
            PangoCairo.show_layout(cr, lay)
            cr.pop_group_to_source()

            # Smooth left & right edge alpha gradient mask
            fade = min(self.FADE_PX, w / 4.0)
            grad = cairo.LinearGradient(0, 0, w, 0)
            grad.add_color_stop_rgba(0.0, 0, 0, 0, 0.0)
            grad.add_color_stop_rgba(fade / w, 0, 0, 0, 1.0)
            grad.add_color_stop_rgba(1.0 - (fade / w), 0, 0, 0, 1.0)
            grad.add_color_stop_rgba(1.0, 0, 0, 0, 0.0)
            cr.mask(grad)
            cr.restore()
        else:
            static_lay = self.create_pango_layout(self.text)
            static_lay.set_font_description(self.font_desc)
            static_lay.set_width(max(1, w) * Pango.SCALE)
            static_lay.set_ellipsize(Pango.EllipsizeMode.END)
            cr.set_source_rgb(r, g, b)
            cr.move_to(0, y)
            PangoCairo.show_layout(cr, static_lay)
        return False


class MprisPopup(Gtk.Window):
    def __init__(self):
        super().__init__(type=Gtk.WindowType.TOPLEVEL)

        self.set_title("Waybar Media Player")
        self.set_role("waybar-mpris-popup")
        self.set_default_size(WIN_WIDTH, WIN_HEIGHT)
        self.set_decorated(False)
        self.set_skip_taskbar_hint(True)
        self.set_skip_pager_hint(True)

        self.active_player = None
        self.user_pinned_player = False
        self.last_playing_set = set()
        self.art_key = None
        self.art_source = None
        self.pixbuf = None
        self.is_dragging = False
        self._seeking_lockout = 0.0
        self.can_seek = False
        self.total_length = 0
        self._pos_tracker = {
            "track_id": None,
            "pos": 0.0,
            "last_raw_pos": -1.0,
            "last_time": time.time(),
            "has_real": False,
        }
        self.has_gained_focus = False
        self.allow_auto_close = False
        self._running = True

        try:
            Gtk.Settings.get_default().set_property("gtk-primary-button-warps-slider", True)
        except Exception:
            pass
        self.setup_css()
        self.build_ui()

        # Initial synchronous snapshot so the window opens populated immediately
        snap = self.collect_snapshot()
        self.apply_snapshot(snap)

        # Synchronously query active playback position and set slider/timestamp before mapping window
        if self.active_player:
            live_pos = query_player_position(self.active_player)
            if live_pos > 0.05:
                self._pos_tracker["pos"] = live_pos
                self._pos_tracker["last_raw_pos"] = live_pos
                self._pos_tracker["last_time"] = time.time()
                if self.total_length > 0:
                    self.scale.set_range(0, self.total_length)
                    self.scale.set_value(min(live_pos, self.total_length))
                else:
                    self.scale.set_range(0, max(100.0, live_pos * 1.5))
                    self.scale.set_value(live_pos)
                self.lbl_elapsed.set_text(format_time(live_pos))

        # Background polling thread so subprocess calls never block the 60 FPS UI loop
        self._poll_thread = threading.Thread(target=self._poll_loop, daemon=True)
        self._poll_thread.start()

        # Startup grace period (0.4s) before focus-loss auto-close can trigger
        GLib.timeout_add(400, self.enable_auto_close)
        GLib.timeout_add(250, self.arm_focus_tracking)

        self.connect("notify::is-active", self.on_is_active)
        self.connect("focus-out-event", self.on_focus_out)
        self.connect("key-press-event", self.on_key_press)
        self.connect("destroy", self.cleanup)

        self.start_hyprland_ipc_listener()

    def enable_auto_close(self):
        self.allow_auto_close = True
        return False

    def setup_css(self):
        css = b"""
        @import url("file:///home/delata/.config/waybar/colors.css");
        @define-color foreground @fg;

        * {
            font-family: "JetBrainsMono Nerd Font", "JetBrainsMonoNL Nerd Font", monospace;
        }
        window, window.csd, decoration {
            background-color: @bg;
            color: @foreground;
            border: 2px solid alpha(@accent, 0.6);
            border-radius: 12px;
            box-shadow: none;
            margin: 0;
        }
        decoration {
            border: none;
        }
        .mpris-container {
            padding: 10px 14px 12px 14px;
            background-color: @bg;
            border-radius: 12px;
        }
        .mpris-header {
            padding-bottom: 5px;
            border-bottom: 1px solid alpha(@accent, 0.25);
            margin-bottom: 8px;
        }
        .player-pill,
        .player-pill label {
            background-color: @surface;
            color: @accent;
            border: 1px solid alpha(@accent, 0.45);
            border-radius: 999px;
            padding: 2px 10px;
            font-size: 11px;
            font-weight: 700;
        }
        .player-pill:hover,
        .player-pill:hover label {
            background-color: alpha(@accent, 0.15);
            border-color: @accent;
            color: @accent;
        }
        .status-badge {
            color: @accent;
            font-size: 11px;
            font-weight: 600;
        }
        .art-card {
            background-color: @surface;
            color: @accent;
        }
        .track-title {
            color: @accent;
            font-size: 13px;
            font-weight: 700;
        }
        .track-artist {
            color: alpha(@foreground, 0.85);
            font-size: 11px;
            font-weight: 600;
        }
        .track-album {
            color: alpha(@foreground, 0.70);
            font-size: 10px;
            font-style: italic;
        }
        .time-label {
            color: @accent;
            font-size: 10px;
            font-weight: 600;
            min-width: 36px;
        }
        scale trough {
            background-image: none;
            border: none;
            background-color: alpha(@secondary, 0.35);
            border-radius: 3px;
            min-height: 4px;
        }
        scale trough highlight {
            background-image: none;
            border: none;
            background-color: @accent;
            border-radius: 3px;
        }
        scale slider {
            background-color: @accent;
            border-radius: 6px;
            min-width: 10px;
            min-height: 10px;
            margin: -3px;
        }
        scale.no-position slider {
            background-color: transparent;
            min-width: 0;
            min-height: 0;
            margin: 0;
        }
        scale.no-position trough highlight {
            background-color: transparent;
        }
        scale slider:hover {
            background-color: @foreground;
            min-width: 12px;
            min-height: 12px;
            margin: -4px;
        }
        button.ctrl-btn,
        .ctrl-btn {
            background-image: none;
            background-color: alpha(@accent, 0.22);
            color: @accent;
            border: 1.5px solid alpha(@accent, 0.50);
            border-radius: 999px;
            min-width: 36px;
            min-height: 36px;
            padding: 0;
            box-shadow: 0 2px 6px alpha(@bg, 0.4);
            transition: all 0.2s cubic-bezier(0.165, 0.84, 0.44, 1);
        }
        button.ctrl-btn label,
        .ctrl-btn label {
            color: @accent;
            font-size: 16px;
            font-weight: 700;
        }
        button.ctrl-btn:hover,
        .ctrl-btn:hover {
            background-image: none;
            background-color: alpha(@accent, 0.38);
            border-color: @accent;
            box-shadow: 0 2px 10px alpha(@accent, 0.35);
        }
        button.ctrl-btn:hover label,
        .ctrl-btn:hover label {
            color: @accent;
        }
        button.ctrl-btn:active,
        .ctrl-btn:active {
            background-image: none;
            background-color: alpha(@accent, 0.55);
        }
        button.ctrl-btn-primary,
        .ctrl-btn-primary {
            background-image: none;
            background-color: @accent;
            color: @bg;
            border: none;
            border-radius: 999px;
            min-width: 42px;
            min-height: 42px;
            padding: 0;
            box-shadow: 0 2px 10px alpha(@accent, 0.45);
            transition: all 0.2s cubic-bezier(0.165, 0.84, 0.44, 1);
        }
        button.ctrl-btn-primary label,
        .ctrl-btn-primary label {
            color: @bg;
            font-size: 20px;
            font-weight: 800;
        }
        button.ctrl-btn-primary:hover,
        .ctrl-btn-primary:hover {
            background-image: none;
            background-color: alpha(@accent, 0.88);
            box-shadow: 0 4px 16px alpha(@accent, 0.60);
        }
        button.ctrl-btn-primary:active,
        .ctrl-btn-primary:active {
            background-image: none;
            background-color: alpha(@accent, 0.72);
        }
        """
        provider = Gtk.CssProvider()
        provider.load_from_data(css)
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(),
            provider,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
        )

    def build_ui(self):
        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        outer.get_style_context().add_class("mpris-container")

        # Top Header Bar: Player Switcher Pill + Status Text
        header_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        header_box.get_style_context().add_class("mpris-header")

        self.btn_player = Gtk.Button()
        self.btn_player.get_style_context().add_class("player-pill")
        self.btn_player.connect("clicked", self.on_switch_player)
        header_box.pack_start(self.btn_player, False, False, 0)

        self.lbl_status = Gtk.Label()
        self.lbl_status.get_style_context().add_class("status-badge")
        self.lbl_status.set_xalign(1.0)
        header_box.pack_end(self.lbl_status, True, True, 0)

        outer.pack_start(header_box, False, False, 0)

        # Main Body: 148x148 Artwork Box on left, Metadata & Controls on right
        body_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=16)

        self.art_area = Gtk.DrawingArea()
        self.art_area.set_size_request(ART_SIZE, ART_SIZE)
        self.art_area.set_valign(Gtk.Align.CENTER)
        self.art_area.set_halign(Gtk.Align.START)
        self.art_area.connect("draw", self.on_draw_art)
        body_box.pack_start(self.art_area, False, False, 0)

        # Right Column
        right_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        right_box.set_valign(Gtk.Align.CENTER)

        # 60 FPS Cairo/Pango Marquee Title
        self.lbl_title = Marquee("track-title")
        right_box.pack_start(self.lbl_title, False, False, 0)

        # Artist Label
        self.lbl_artist = Gtk.Label()
        self.lbl_artist.get_style_context().add_class("track-artist")
        self.lbl_artist.set_xalign(0.0)
        self.lbl_artist.set_ellipsize(Pango.EllipsizeMode.END)
        self.lbl_artist.set_line_wrap(False)
        right_box.pack_start(self.lbl_artist, False, False, 0)

        # Album Label
        self.lbl_album = Gtk.Label()
        self.lbl_album.get_style_context().add_class("track-album")
        self.lbl_album.set_xalign(0.0)
        self.lbl_album.set_ellipsize(Pango.EllipsizeMode.END)
        self.lbl_album.set_line_wrap(False)
        self.lbl_album.set_no_show_all(True)
        right_box.pack_start(self.lbl_album, False, False, 0)

        # Progress / Seek Bar Row
        seek_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        self.lbl_elapsed = Gtk.Label(label="00:00")
        self.lbl_elapsed.get_style_context().add_class("time-label")
        self.lbl_elapsed.set_xalign(0.0)
        seek_box.pack_start(self.lbl_elapsed, False, False, 0)

        self.scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 1)
        self.scale.set_draw_value(False)
        self.scale.connect("button-press-event", self.on_scale_press)
        self.scale.connect("button-release-event", self.on_scale_release)
        self.scale.connect("change-value", self.on_scale_change_value)
        seek_box.pack_start(self.scale, True, True, 0)

        self.lbl_duration = Gtk.Label(label="00:00")
        self.lbl_duration.get_style_context().add_class("time-label")
        self.lbl_duration.set_xalign(1.0)
        self.lbl_duration.set_no_show_all(True)
        seek_box.pack_end(self.lbl_duration, False, False, 0)

        right_box.pack_start(seek_box, False, False, 4)

        # Transport Controls Row
        ctrl_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=16)
        ctrl_box.set_halign(Gtk.Align.CENTER)
        ctrl_box.set_valign(Gtk.Align.CENTER)
        ctrl_box.set_margin_top(6)
        ctrl_box.set_margin_bottom(2)

        self.btn_prev = Gtk.Button(label="󰒮")
        self.btn_prev.get_style_context().add_class("ctrl-btn")
        self.btn_prev.connect("clicked", self.on_prev_clicked)
        ctrl_box.pack_start(self.btn_prev, False, False, 0)

        self.btn_play = Gtk.Button(label="󰐊")
        self.btn_play.get_style_context().add_class("ctrl-btn-primary")
        self.btn_play.connect("clicked", self.on_play_pause_clicked)
        ctrl_box.pack_start(self.btn_play, False, False, 0)

        self.btn_next = Gtk.Button(label="󰒭")
        self.btn_next.get_style_context().add_class("ctrl-btn")
        self.btn_next.connect("clicked", self.on_next_clicked)
        ctrl_box.pack_start(self.btn_next, False, False, 0)

        right_box.pack_start(ctrl_box, False, False, 0)
        body_box.pack_start(right_box, True, True, 0)

        outer.pack_start(body_box, True, True, 0)
        self.add(outer)

    def on_draw_art(self, widget, cr):
        w = widget.get_allocated_width()
        h = widget.get_allocated_height()
        r = 10.0

        def rounded(inset):
            x0, y0, x1, y1 = inset, inset, w - inset, h - inset
            rr = r - inset
            cr.new_sub_path()
            cr.arc(x1 - rr, y0 + rr, rr, -math.pi / 2, 0)
            cr.arc(x1 - rr, y1 - rr, rr, 0, math.pi / 2)
            cr.arc(x0 + rr, y1 - rr, rr, math.pi / 2, math.pi)
            cr.arc(x0 + rr, y0 + rr, rr, math.pi, 3 * math.pi / 2)
            cr.close_path()

        ctx = widget.get_style_context()
        accent_col = ctx.get_color(Gtk.StateFlags.NORMAL)
        ar, ag, ab = accent_col.red, accent_col.green, accent_col.blue

        rounded(0)
        if self.pixbuf:
            cr.save()
            cr.clip()
            Gdk.cairo_set_source_pixbuf(
                cr, self.pixbuf, (w - self.pixbuf.get_width()) / 2, (h - self.pixbuf.get_height()) / 2)
            cr.paint()
            cr.restore()
        else:
            cr.set_source_rgb(30 / 255, 30 / 255, 32 / 255)
            cr.fill()
            cr.select_font_face("JetBrainsMono Nerd Font", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
            cr.set_font_size(52)
            ext = cr.text_extents("󰎆")
            cr.move_to((w - ext.width) / 2 - ext.x_bearing, (h - ext.height) / 2 - ext.y_bearing)
            cr.set_source_rgb(ar, ag, ab)
            cr.show_text("󰎆")

        # Subtle inner border
        rounded(0.5)
        cr.set_source_rgba(ar, ag, ab, 0.25)
        cr.set_line_width(1.0)
        cr.stroke()

    def get_player_list(self):
        try:
            res = subprocess.run(
                ["playerctl", "-l"],
                capture_output=True,
                text=True,
                timeout=1,
            )
            if res.returncode == 0:
                raw = [line.strip() for line in res.stdout.strip().splitlines() if line.strip()]
                # Deduplicate instance aliases (e.g. discard 'vlc' if 'vlc.instance2' exists)
                instances = {p.split(".")[0] for p in raw if "." in p}
                dedup = []
                for p in raw:
                    if "." not in p and p in instances:
                        continue
                    if p not in dedup:
                        dedup.append(p)
                # Hide duplicate browser entries when plasma-browser-integration is present
                if any(n.split(".")[0] == "plasma-browser-integration" for n in dedup):
                    dedup = [n for n in dedup if n.split(".")[0] not in ("firefox", "brave")]
                # Prioritize plasma-browser-integration over firefox (stable sort keeps others in order)
                dedup.sort(key=lambda n: 0 if n.split(".")[0] == "plasma-browser-integration" else 1)
                return dedup
        except Exception as e:
            log_error(f"get_player_list error: {e}")
        return []

    def get_player_data(self, player_name):
        data = {
            "player": player_name,
            "status": "Stopped",
            "title": "No media playing",
            "artist": "",
            "album": "",
            "art_url": "",
            "page_url": "",
            "length": 0,
            "position": 0,
        }
        if not player_name:
            return data

        try:
            res = subprocess.run(
                [
                    "playerctl",
                    "-p",
                    player_name,
                    "metadata",
                    "--format",
                    "{{title}}\t{{artist}}\t{{album}}\t{{mpris:artUrl}}\t{{mpris:length}}\t{{position}}\t{{status}}\t{{xesam:url}}",
                ],
                capture_output=True,
                text=True,
                timeout=1.2,
            )
            if res.returncode == 0 and res.stdout.strip():
                # Take first line without stripping leading/trailing tab column separators
                lines = [l for l in res.stdout.splitlines() if l.strip()]
                if lines:
                    first_line = lines[0].rstrip("\r\n")
                    parts = first_line.split("\t")
                    if len(parts) >= 1 and parts[0]:
                        data["title"] = parts[0]
                    if len(parts) >= 2 and parts[1]:
                        data["artist"] = parts[1]
                    if len(parts) >= 3 and parts[2]:
                        data["album"] = parts[2]
                    if len(parts) >= 4 and parts[3]:
                        data["art_url"] = parts[3]
                    if len(parts) >= 5 and parts[4]:
                        data["length"] = _safe_int(parts[4], divisor=1000000)
                    if len(parts) >= 6 and parts[5]:
                        data["position"] = _safe_int(parts[5], divisor=1000000)
                    if len(parts) >= 7 and parts[6]:
                        data["status"] = parts[6]
                    if len(parts) >= 8 and parts[7]:
                        data["page_url"] = parts[7]
            else:
                st_res = subprocess.run(
                    ["playerctl", "-p", player_name, "status"],
                    capture_output=True,
                    text=True,
                    timeout=1,
                )
                if st_res.returncode == 0 and st_res.stdout.strip():
                    data["status"] = st_res.stdout.strip()
        except Exception as e:
            log_error(f"Error getting player data for {player_name}: {e}")

        # Fallback: if title is empty on local file, derive from filename
        if (not data["title"] or data["title"] == "No media playing") and data["page_url"]:
            local_p = _local_path_from_url(data["page_url"])
            if local_p:
                data["title"] = os.path.splitext(os.path.basename(local_p))[0]

        # Fallback: if length is 0 on YouTube, fetch or probe duration
        if data["length"] <= 0 and data["page_url"]:
            m_yt = YT_RE.search(data["page_url"])
            if m_yt:
                vid = m_yt.group(1)
                cache_key = f"yt_dur:{vid}"
                if cache_key in _duration_cache:
                    data["length"] = _duration_cache[cache_key]
                else:
                    dur = extract_youtube_duration(data["page_url"])
                    if dur > 0:
                        data["length"] = dur

        # Fallback: if length is 0 on a local media file, probe via ffprobe
        if data["length"] <= 0 and data["page_url"]:
            probed = probe_local_duration(data["page_url"])
            if probed > 0:
                data["length"] = probed

        # Query active position via D-Bus / playerctl
        data["raw_position"] = 0.0
        if data["status"].lower() in ("playing", "paused"):
            pos_val = query_player_position(player_name)
            if pos_val > 0.05:
                data["raw_position"] = pos_val
                data["position"] = int(pos_val)
            elif data["position"] > 0:
                data["raw_position"] = float(data["position"])

        return data

    def collect_snapshot(self):
        players = self.get_player_list()
        if not players:
            return {"players": [], "all_data": {}}
        all_data = {}
        for p in players:
            all_data[p] = self.get_player_data(p)
        return {"players": players, "all_data": all_data}

    def _poll_loop(self):
        while self._running:
            time.sleep(0.5)
            if not self._running:
                break
            try:
                snap = self.collect_snapshot()
                GLib.idle_add(self.apply_snapshot, snap)
            except Exception as e:
                log_error(f"Polling loop exception: {e}")

    def trigger_refresh(self):
        def _once():
            time.sleep(0.08)
            try:
                snap = self.collect_snapshot()
                GLib.idle_add(self.apply_snapshot, snap)
            except Exception as e:
                log_error(f"trigger_refresh error: {e}")
        threading.Thread(target=_once, daemon=True).start()

    def request_art(self, data):
        """Resolve artwork for the current track in a worker thread (UI never blocks)."""
        key = (data["player"], data["title"], data["artist"], data["album"], data["art_url"], data["page_url"])
        if key == self.art_key:
            return
        self.art_key = key
        self.pixbuf = None
        self.art_source = None
        self.art_area.queue_draw()

        def worker():
            try:
                path, source = resolve_art(
                    data["art_url"], data["page_url"], data["artist"],
                    data["title"], data["album"],
                )
                GLib.idle_add(self.apply_art, key, path, source)
            except Exception as e:
                log_error(f"request_art worker error: {e}")

        threading.Thread(target=worker, daemon=True).start()

    def apply_art(self, key, path, source):
        if key != self.art_key:
            return False
        self.art_source = source
        self.pixbuf = load_and_crop_pixbuf(path, ART_SIZE) if path else None
        self.art_area.queue_draw()
        try:
            os.makedirs(CACHE_DIR, exist_ok=True)
            with open(os.path.join(CACHE_DIR, "last_source.txt"), "w", encoding="utf-8") as f:
                f.write(f"source={source}\ncache={path}\npixbuf={'yes' if self.pixbuf else 'no'}\n")
        except OSError:
            pass
        return False

    def apply_snapshot(self, snap):
        players = snap.get("players", [])
        all_data = snap.get("all_data", {})

        if not players:
            self.active_player = None
            self.btn_player.set_label("󰎆 No Player")
            self.btn_player.set_sensitive(False)
            self.lbl_status.set_text("Inactive")
            self.lbl_title.set_text("No media playing")
            self.lbl_artist.set_text("Launch an MPRIS player")
            self.lbl_album.hide()
            self.lbl_title.set_playing(False)
            self.lbl_elapsed.set_text("--:--")
            self.lbl_duration.hide()
            self.scale.set_sensitive(False)
            self.scale.set_value(0)
            self.btn_prev.set_sensitive(False)
            self.btn_play.set_sensitive(False)
            self.btn_next.set_sensitive(False)
            self.btn_play.set_label("󰐊")
            self.pixbuf = None
            self.art_key = None
            self.art_area.queue_draw()
            return False

        # Smart prioritization:
        # 1. If a player just started Playing (and wasn't playing before), switch to it automatically.
        # 2. If user hasn't manually pinned a player, or active_player is Paused while another player is Playing,
        #    prefer the Playing player.
        playing_now = {p for p in players if all_data.get(p, {}).get("status", "").lower() == "playing"}
        newly_playing = playing_now - self.last_playing_set
        self.last_playing_set = playing_now

        if self.active_player not in players:
            self.active_player = None
            self.user_pinned_player = False

        if newly_playing:
            for p in players:
                if p in newly_playing:
                    self.active_player = p
                    self.user_pinned_player = False
                    break
        elif not self.user_pinned_player or self.active_player is None:
            if playing_now:
                if self.active_player not in playing_now:
                    for p in players:
                        if p in playing_now:
                            self.active_player = p
                            break
            elif self.active_player is None:
                self.active_player = players[0]

        # Switcher label
        icon = get_player_icon(self.active_player)
        name = format_player_name(self.active_player)
        if len(players) > 1:
            self.btn_player.set_label(f"{icon} {name}  ⇄")
            self.btn_player.set_tooltip_text(f"Switch active player ({len(players)} available)")
            self.btn_player.set_sensitive(True)
        else:
            self.btn_player.set_label(f"{icon} {name}")
            self.btn_player.set_tooltip_text(f"Player: {name}")
            self.btn_player.set_sensitive(True)

        data = all_data.get(self.active_player) or self.get_player_data(self.active_player)
        status = data["status"]
        self.lbl_status.set_text(status.capitalize())

        if status.lower() == "playing":
            self.btn_play.set_label("󰏤")
        else:
            self.btn_play.set_label("󰐊")

        self.btn_play.set_sensitive(True)
        self.btn_prev.set_sensitive(True)
        self.btn_next.set_sensitive(True)

        # Metadata labels
        self.lbl_title.set_text(data["title"])
        artist_disp = data["artist"]
        if not artist_disp:
            local_p = _local_path_from_url(data["page_url"])
            artist_disp = f"Local Media ({name})" if local_p else name
        self.lbl_artist.set_text(artist_disp)
        self.lbl_title.set_playing(status.lower() == "playing")

        album_source = data["album"]
        if album_source:
            self.lbl_album.set_text(album_source)
            self.lbl_album.show()
        else:
            self.lbl_album.hide()

        # Length and position
        self.total_length = data["length"]

        now = time.time()
        track_id = (self.active_player, data["title"], data.get("page_url", ""))
        raw_pos = data.get("raw_position", 0.0)
        status_lower = status.lower()

        locked = now < self._seeking_lockout and track_id == self._pos_tracker["track_id"]
        if locked:
            # Ignore stale position polls right after a seek; advance locally, never roll back
            dt = now - self._pos_tracker["last_time"]
            if status_lower == "playing" and 0.0 < dt < 2.5:
                self._pos_tracker["pos"] += dt
            self._pos_tracker["last_time"] = now
        elif track_id != self._pos_tracker["track_id"]:
            self._pos_tracker["track_id"] = track_id
            self._pos_tracker["pos"] = raw_pos if raw_pos > 0.05 else 0.0
            self._pos_tracker["last_raw_pos"] = raw_pos
            self._pos_tracker["last_time"] = now
            self._pos_tracker["has_real"] = raw_pos > 0.05
        else:
            if raw_pos > 0.05:
                self._pos_tracker["has_real"] = True
            if raw_pos > 0.05 and abs(raw_pos - self._pos_tracker["pos"]) > 1.2:
                self._pos_tracker["pos"] = raw_pos
                self._pos_tracker["last_raw_pos"] = raw_pos
                self._pos_tracker["last_time"] = now
            elif status_lower == "playing":
                dt = now - self._pos_tracker["last_time"]
                if 0.0 < dt < 2.5:
                    self._pos_tracker["pos"] += dt
                self._pos_tracker["last_time"] = now
            else:
                self._pos_tracker["last_time"] = now

        if self.total_length > 0:
            self._pos_tracker["pos"] = min(self._pos_tracker["pos"], float(self.total_length))

        current_pos = max(0.0, self._pos_tracker["pos"])

        can_seek = data.get("can_seek", True)

        self.scale.get_style_context().remove_class("no-position")

        if self.total_length > 0:
            self.can_seek = True
            self.scale.set_sensitive(True)
            self.scale.set_range(0, self.total_length)
            if not self.is_dragging:
                self.scale.set_value(min(current_pos, self.total_length))
            self.lbl_elapsed.set_text(format_time(current_pos))
            self.lbl_duration.set_text(format_time(self.total_length))
            self.lbl_duration.show()
        else:
            # Do NOT disable progress slider or mark as "Live" unless genuinely unseekable
            if can_seek:
                self.can_seek = True
                self.scale.set_sensitive(True)
                max_range = max(100.0, current_pos * 1.5)
                self.scale.set_range(0, max_range)
                if not self.is_dragging:
                    self.scale.set_value(current_pos)
                self.lbl_elapsed.set_text(format_time(current_pos))
                self.lbl_duration.set_text("--:--")
                self.lbl_duration.show()
            else:
                self.can_seek = False
                self.scale.set_sensitive(False)
                self.scale.set_value(0)
                if status_lower == "playing":
                    self.lbl_elapsed.set_text("Live")
                else:
                    self.lbl_elapsed.set_text("00:00")
                self.lbl_duration.hide()

        # Artwork
        self.request_art(data)
        return False

    def on_switch_player(self, _btn):
        snap = self.collect_snapshot()
        players = snap.get("players", [])
        if not players:
            return
        if self.active_player in players:
            idx = players.index(self.active_player)
            self.active_player = players[(idx + 1) % len(players)]
        else:
            self.active_player = players[0]
        self.user_pinned_player = True
        self.art_key = None
        self.pixbuf = None
        self.apply_snapshot(snap)

    def on_prev_clicked(self, _btn):
        if self.active_player:
            subprocess.run(["playerctl", "-p", self.active_player, "previous"], capture_output=True)
            self.trigger_refresh()

    def on_play_pause_clicked(self, _btn):
        if self.active_player:
            subprocess.run(["playerctl", "-p", self.active_player, "play-pause"], capture_output=True)
            self.trigger_refresh()

    def on_next_clicked(self, _btn):
        if self.active_player:
            subprocess.run(["playerctl", "-p", self.active_player, "next"], capture_output=True)
            self.trigger_refresh()

    def on_scale_press(self, _widget, event):
        # GTK warps the slider to the click point (gtk-primary-button-warps-slider); seek once on release
        if event.button == 1:
            self.is_dragging = True
            self._seeking_lockout = time.time() + 1.2
        return False

    def on_scale_release(self, _widget, event):
        if event.button == 1 and self.is_dragging:
            self.is_dragging = False
            self.seek_to(self.scale.get_value())
        return False

    def on_scale_change_value(self, _scale, _scroll_type, value):
        if self.is_dragging:
            self._seeking_lockout = time.time() + 1.2
            self.lbl_elapsed.set_text(format_time(value))
        else:
            self.seek_to(value)
        return False

    def seek_to(self, sec):
        if self.active_player and self.can_seek:
            sec_val = max(0.0, float(sec))
            if self.total_length > 0:
                sec_val = min(sec_val, float(self.total_length))
            now = time.time()
            self._seeking_lockout = now + 1.2
            self._pos_tracker["pos"] = sec_val
            self._pos_tracker["last_time"] = now
            self._pos_tracker["has_real"] = True
            self.lbl_elapsed.set_text(format_time(sec_val))
            if not self.is_dragging:
                self.scale.set_value(sec_val)
            player = self.active_player
            threading.Thread(target=set_player_position, args=(player, sec_val), daemon=True).start()

    def arm_focus_tracking(self):
        if self.is_active():
            self.has_gained_focus = True
        return False

    def on_is_active(self, _widget, _pspec):
        if self.is_active():
            self.has_gained_focus = True
        elif self.has_gained_focus and self.allow_auto_close:
            self.cleanup()

    def on_focus_out(self, _widget, _event):
        if self.has_gained_focus and self.allow_auto_close:
            self.cleanup()
        return False

    def on_key_press(self, _widget, event):
        if event.keyval == Gdk.KEY_Escape:
            self.cleanup()
            return True
        return False

    def start_hyprland_ipc_listener(self):
        his = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
        if not his:
            return
        sock_path = f"/run/user/{os.getuid()}/hypr/{his}/.socket2.sock"
        if not os.path.exists(sock_path):
            sock_path = f"/tmp/hypr/{his}/.socket2.sock"
            if not os.path.exists(sock_path):
                return

        def listener():
            # Wait for window to map and startup grace period before acting on socket events
            time.sleep(0.4)
            try:
                s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
                s.connect(sock_path)
                buf = ""
                while self._running:
                    data = s.recv(1024).decode("utf-8", errors="ignore")
                    if not data:
                        break
                    buf += data
                    while "\n" in buf:
                        line, buf = buf.split("\n", 1)
                        line = line.strip()
                        if not self.allow_auto_close:
                            continue
                        if line.startswith("activewindow>>"):
                            target = line.split(">>", 1)[1]
                            cls = target.split(",", 1)[0].strip()
                            if cls and cls != "waybar-mpris-popup":
                                GLib.idle_add(self.cleanup)
                                return
                        elif line.startswith("workspace>>") or line.startswith("focusedmon>>"):
                            GLib.idle_add(self.cleanup)
                            return
            except Exception as e:
                log_error(f"Hyprland IPC listener exception: {e}")

        t = threading.Thread(target=listener, daemon=True)
        t.start()

    def cleanup(self, *_args):
        self._running = False
        try:
            if os.path.exists(PID_FILE):
                os.remove(PID_FILE)
        except OSError:
            pass
        try:
            if Gtk.main_level() > 0:
                Gtk.main_quit()
        except Exception:
            pass
        sys.exit(0)


def main():
    toggle_existing()

    with open(PID_FILE, "w", encoding="utf-8") as f:
        f.write(str(os.getpid()))

    GLib.set_prgname("waybar-mpris-popup")
    GLib.set_application_name("Waybar Media Player")

    win = MprisPopup()
    signal.signal(signal.SIGTERM, win.cleanup)
    signal.signal(signal.SIGINT, win.cleanup)

    win.show_all()
    Gtk.main()


if __name__ == "__main__":
    main()
