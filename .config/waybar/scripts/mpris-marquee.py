#!/usr/bin/env python3
"""
Waybar custom/mpris helper: outputs JSON lines for the top-bar media capsule.
- Background thread polls `playerctl -a metadata` every 1.5s (zero subprocess delay in render loop).
- Automatically prioritizes any player with status == "Playing" over "Paused".
- Main loop scrolls "Title — Artist" horizontally every 110ms (~9 FPS) while playing,
  and displays a static ellipsized string when paused.
"""
import html
import json
import os
import subprocess
import sys
import threading
import time
import urllib.parse

WIDTH = 30
TICK = 0.145  # 145ms for readable, smooth marquee scroll (140ms-150ms range)
POLL_INTERVAL = 2.0
SEP = " • "  # Clean separator
ICONS = {
    "firefox": "󰈹",
    "plasma-browser-integration": "󰈹",
    "spotify": "󰓇",
    "mpv": "󰐹",
    "vlc": "󰕼",
    "brave": "󰖟",
    "chromium": "󰊯",
    "chrome": "󰊯",
}
FMT = "{{playerInstance}}\t{{playerName}}\t{{status}}\t{{title}}\t{{artist}}\t{{xesam:url}}"

_lock = threading.Lock()
_current_track = None  # tuple: (player_name, status, title, artist, url) or None


def _clean_title_from_url(url):
    if not url:
        return ""
    try:
        if url.startswith("file://"):
            p = urllib.parse.unquote(urllib.parse.urlparse(url).path)
        else:
            p = url
        base = os.path.splitext(os.path.basename(p))[0]
        return base
    except Exception:
        return ""


def candidate_score(c):
    # c: (inst, name, status, title, artist, url)
    _, name, status, title, artist, _ = c
    score = 0
    st = status.lower()
    if st == "playing":
        score += 1000
    elif st == "paused":
        score += 500

    base = name.split(".")[0].lower()
    if base in ("spotify", "mpv", "vlc"):
        score += 300
    elif "plasma-browser-integration" in base:
        score += 250
    elif base in ("firefox", "chrome", "chromium", "brave"):
        score += 50

    if artist:
        score += 200

    # Penalize raw Spotify web playlist headers ("Playlist - playlist by User | Spotify")
    if " - playlist by " in title.lower():
        score -= 400
    elif title and title.lower() != base:
        score += 50

    return score


def poll_best_player():
    try:
        r = subprocess.run(
            ["playerctl", "-a", "metadata", "--format", FMT],
            capture_output=True,
            text=True,
            timeout=1.2,
        )
        if r.returncode != 0 or not r.stdout.strip():
            # If metadata is empty, check playerctl -l + status
            l_res = subprocess.run(["playerctl", "-l"], capture_output=True, text=True, timeout=0.8)
            if l_res.returncode == 0 and l_res.stdout.strip():
                players = [line.strip() for line in l_res.stdout.strip().splitlines() if line.strip()]
                for p in players:
                    st_res = subprocess.run(["playerctl", "-p", p, "status"], capture_output=True, text=True, timeout=0.8)
                    st = st_res.stdout.strip() if st_res.returncode == 0 else "Stopped"
                    base = p.split(".")[0].lower()
                    return (base, st, base.capitalize(), "", "")
            return None

        candidates = []
        for line in r.stdout.splitlines():
            if not line.strip():
                continue
            parts = line.split("\t")
            while len(parts) < 6:
                parts.append("")
            inst, name, status, title, artist, url = [p.strip() for p in parts[:6]]

            if not title and url:
                title = _clean_title_from_url(url)
            if not title and not artist:
                title = name.capitalize()

            # Clean up Spotify web tab titles if artist is empty
            if not artist and " | Spotify" in title:
                clean = title.replace(" | Spotify", "").strip()
                if " • " in clean:
                    t, a = clean.split(" • ", 1)
                    title, artist = t.strip(), a.strip()
                elif " - playlist by " not in clean and " - " in clean:
                    t, a = clean.split(" - ", 1)
                    title, artist = t.strip(), a.strip()
                else:
                    title = clean

            candidates.append((inst, name.lower(), status, title, artist, url))

        if not candidates:
            return None

        # Deduplicate instance aliases (discard bare 'vlc' if 'vlc.instance2' exists)
        instance_bases = {c[0].split(".")[0] for c in candidates if "." in c[0]}
        filtered = []
        for c in candidates:
            inst_name = c[0]
            if "." not in inst_name and inst_name in instance_bases:
                continue
            filtered.append(c)

        if not filtered:
            filtered = candidates

        # Filter out duplicate raw browser entries when plasma-browser-integration is present
        if any("plasma-browser-integration" in c[1] for c in filtered):
            filtered = [c for c in filtered if c[1].split(".")[0] not in ("firefox", "brave", "chrome", "chromium")]

        if not filtered:
            filtered = candidates

        # Sort candidates by smart score (Playing status, real artist, rich metadata)
        filtered.sort(key=candidate_score, reverse=True)

        inst, name, status, title, artist, url = filtered[0]
        return (name, status, title, artist, url)
    except Exception:
        return None


def follow_listener_thread():
    """Event-driven listener using `playerctl --follow` for instantaneous in-memory updates."""
    global _current_track
    while True:
        try:
            proc = subprocess.Popen(
                ["playerctl", "-a", "metadata", "--format", FMT, "--follow"],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                bufsize=1,
            )
            for line in proc.stdout:
                line = line.strip()
                if not line:
                    continue
                track = poll_best_player()
                with _lock:
                    _current_track = track
        except Exception:
            pass
        time.sleep(1.0)


def poller_thread():
    global _current_track
    while True:
        track = poll_best_player()
        with _lock:
            _current_track = track
        time.sleep(POLL_INTERVAL)


def emit(obj):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def main():
    global _current_track
    _current_track = poll_best_player()
    t_poll = threading.Thread(target=poller_thread, daemon=True)
    t_poll.start()
    t_follow = threading.Thread(target=follow_listener_thread, daemon=True)
    t_follow.start()

    pos = 0
    last_key = None
    last_emitted = None

    while True:
        with _lock:
            track = _current_track

        try:
            if not track:
                payload = {"text": "", "class": "inactive"}
                if payload != last_emitted:
                    emit(payload)
                    last_emitted = payload
            else:
                player, status, title, artist, url = track
                playing = status.lower() == "playing"
                text = f"{title} — {artist}" if artist else title
                track_key = (player, text)
                if track_key != last_key:
                    pos = 0
                    last_key = track_key

                base_player = player.split(".")[0].lower()
                if playing:
                    if "spotify" in url.lower() or "spotify" in base_player:
                        icon = "󰓇"
                    else:
                        icon = ICONS.get(base_player, "󰈹" if "plasma-browser" in base_player else "󰎆")
                else:
                    icon = "󰏤"

                if len(text) > WIDTH:
                    if playing:
                        loop = text + SEP
                        repeats = (WIDTH // len(loop)) + 2
                        buffer = loop * repeats
                        offset = pos % len(loop)
                        shown = buffer[offset:offset + WIDTH]
                        pos = (pos + 1) % len(loop)
                    else:
                        shown = text[:WIDTH - 1] + "…"
                else:
                    shown = text

                payload = {
                    "text": html.escape(f"{icon}  {shown}"),
                    "class": "playing" if playing else "paused",
                    "tooltip": False,
                }
                if playing or payload != last_emitted:
                    emit(payload)
                    last_emitted = payload
        except BrokenPipeError:
            return

        time.sleep(TICK)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
