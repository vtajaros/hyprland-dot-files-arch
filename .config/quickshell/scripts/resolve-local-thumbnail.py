#!/usr/bin/env python3
"""Resolve local media thumbnails from Dolphin/freedesktop cache or generate a fallback."""
import hashlib
import os
import subprocess
import sys
import urllib.parse

AUDIO_EXTS = {
    ".mp3", ".flac", ".m4a", ".ogg", ".opus",
    ".wav", ".aac", ".wma", ".alac", ".aiff",
}
THUMB_SIZES = ("xx-large", "x-large", "large", "normal")


def to_file_url(path: str) -> str:
    return "file://" + urllib.parse.quote(path, safe="/")


def _candidate_uris(local_path: str, raw_url: str) -> list[str]:
    paths = [local_path]
    try:
        real = os.path.realpath(local_path)
        if real and real != local_path:
            paths.append(real)
    except OSError:
        pass

    uris: list[str] = []
    seen: set[str] = set()

    def add(u: str) -> None:
        if u and u not in seen:
            seen.add(u)
            uris.append(u)

    # 1. Qt/KIO QUrl::toEncoded() format used by Dolphin (keeps () unescaped, encodes [])
    for p in paths:
        add("file://" + urllib.parse.quote(p, safe="/-_.~!$&'()*+,;=:@"))

    # 2. Raw MPRIS xesam:url if already a file:// URI
    if raw_url and raw_url.startswith("file://"):
        add(raw_url)

    # 3. Standard RFC-3986 encoding used by GLib/GNOME/Thunar thumbnailers
    for p in paths:
        add("file://" + urllib.parse.quote(p, safe="/-_.~"))

    return uris


def find_freedesktop_thumb(local_path: str, raw_url: str) -> str:
    cache_home = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    thumb_root = os.path.join(cache_home, "thumbnails")
    if not os.path.isdir(thumb_root):
        return ""

    try:
        src_mtime = os.path.getmtime(local_path)
    except OSError:
        src_mtime = 0.0

    uris = _candidate_uris(local_path, raw_url)
    for size_dir in THUMB_SIZES:
        dir_path = os.path.join(thumb_root, size_dir)
        if not os.path.isdir(dir_path):
            continue
        for uri in uris:
            digest = hashlib.md5(uri.encode("utf-8")).hexdigest()
            candidate = os.path.join(dir_path, f"{digest}.png")
            try:
                if (
                    os.path.isfile(candidate)
                    and os.path.getsize(candidate) > 200
                    and os.path.getmtime(candidate) >= src_mtime
                ):
                    return candidate
            except OSError:
                pass
    return ""


def _cleanup(path: str) -> None:
    try:
        if path and os.path.exists(path):
            os.unlink(path)
    except OSError:
        pass


def _valid_file(path: str, min_bytes: int = 500) -> bool:
    try:
        return bool(path) and os.path.isfile(path) and os.path.getsize(path) > min_bytes
    except OSError:
        return False


def _run_ffmpeg_frame(local_path: str, out_path: str, seek_sec: str | None) -> bool:
    cmd = ["ffmpeg", "-nostdin", "-loglevel", "error", "-y"]
    if seek_sec is not None:
        cmd.extend(["-ss", seek_sec])
    cmd.extend([
        "-i", local_path,
        "-an", "-frames:v", "1",
        "-vf", "crop=min(iw\\,ih):min(iw\\,ih),scale=300:300",
        "-c:v", "mjpeg", "-q:v", "2",
        out_path,
    ])
    try:
        subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10)
    except Exception:
        pass
    return _valid_file(out_path)


def _run_ffmpegthumbnailer(local_path: str, out_path: str) -> bool:
    cmd = [
        "ffmpegthumbnailer",
        "-i", local_path,
        "-o", out_path,
        "-s", "512",
        "-t", "15%",
        "-q", "9",
        "-c", "jpeg",
    ]
    try:
        subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10)
    except Exception:
        pass
    return _valid_file(out_path)


def main() -> int:
    if len(sys.argv) < 4:
        print("FAIL|")
        return 0

    local_path, raw_url, cache_path = sys.argv[1:4]
    local_path = os.path.abspath(local_path) if local_path else ""
    if not local_path or not os.path.isfile(local_path):
        print("FAIL|")
        return 0

    ext = os.path.splitext(local_path)[1].lower()
    cache_dir = os.path.dirname(cache_path)
    if cache_dir:
        os.makedirs(cache_dir, exist_ok=True)
    tmp_path = f"{cache_path}.{os.getpid()}.tmp.jpg"

    try:
        if ext in AUDIO_EXTS:
            if _valid_file(cache_path):
                print(f"OK|{to_file_url(cache_path)}")
                return 0
            if _run_ffmpeg_frame(local_path, tmp_path, None):
                os.replace(tmp_path, cache_path)
                print(f"OK|{to_file_url(cache_path)}")
                return 0
            _cleanup(tmp_path)
            thumb = find_freedesktop_thumb(local_path, raw_url)
            if thumb:
                print(f"OK|{to_file_url(thumb)}")
                return 0
            print("FAIL|")
            return 0

        # Video / other local media: prefer Dolphin/freedesktop thumbnail cache first
        thumb = find_freedesktop_thumb(local_path, raw_url)
        if thumb:
            print(f"OK|{to_file_url(thumb)}")
            return 0

        if _valid_file(cache_path):
            print(f"OK|{to_file_url(cache_path)}")
            return 0

        if _run_ffmpegthumbnailer(local_path, tmp_path):
            os.replace(tmp_path, cache_path)
            print(f"OK|{to_file_url(cache_path)}")
            return 0
        _cleanup(tmp_path)

        for seek in ("5", "1"):
            if _run_ffmpeg_frame(local_path, tmp_path, seek):
                os.replace(tmp_path, cache_path)
                print(f"OK|{to_file_url(cache_path)}")
                return 0
            _cleanup(tmp_path)

        print("FAIL|")
        return 0
    finally:
        _cleanup(tmp_path)


if __name__ == "__main__":
    raise SystemExit(main())
