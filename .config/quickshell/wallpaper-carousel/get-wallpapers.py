#!/usr/bin/env python3
import os
import json
import hashlib
import subprocess
import concurrent.futures

_CFG_FILE = os.path.expanduser("~/.config/hyprdeck/wallpaper-dir")
_custom_dir = ""
if os.path.isfile(_CFG_FILE):
    try:
        with open(_CFG_FILE, "r", encoding="utf-8") as _f:
            _custom_dir = os.path.expanduser(_f.readline().strip())
    except Exception:
        _custom_dir = ""

DIRS = [_custom_dir] if _custom_dir else [
    "/mnt/BEWD/wallpaper bg/goated",
    os.path.expanduser("~/Pictures/Wallpapers"),
    os.path.expanduser("~/Pictures")
]

THUMB_DIR = os.path.expanduser("~/.cache/wallpaper-carousel-thumbs")
EXTENSIONS = (".jpg", ".jpeg", ".png", ".webp")

def process_wallpaper(item):
    entry, full_path = item
    try:
        st = os.stat(full_path)
        key = hashlib.md5(f"{full_path}:{st.st_mtime_ns}:{st.st_size}".encode()).hexdigest()
        thumb_path = os.path.join(THUMB_DIR, f"{key}_v2.jpg")
        accent_path = os.path.join(THUMB_DIR, f"{key}.accent")

        # Generate 750x470 thumbnail if missing
        if not os.path.isfile(thumb_path):
            tmp_thumb = f"{thumb_path}.tmp.{os.getpid()}.jpg"
            try:
                subprocess.run([
                    "ffmpeg", "-loglevel", "error", "-y", "-i", full_path,
                    "-frames:v", "1",
                    "-vf", "scale=750:470:force_original_aspect_ratio=increase,crop=750:470",
                    "-q:v", "2", tmp_thumb
                ], check=False)
                if os.path.isfile(tmp_thumb) and os.path.getsize(tmp_thumb) > 0:
                    os.replace(tmp_thumb, thumb_path)
            finally:
                try:
                    if os.path.exists(tmp_thumb):
                        os.unlink(tmp_thumb)
                except OSError:
                    pass
        if not os.path.isfile(thumb_path):
            thumb_path = full_path

        # Extract and cache Matugen primary dark accent color
        accent = "#c4bca6"
        if os.path.isfile(accent_path):
            try:
                with open(accent_path, "r") as f:
                    accent = f.read().strip() or accent
            except Exception:
                pass
        else:
            cmd = [
                "matugen", "image", thumb_path,
                "--dry-run", "-j", "hex",
                "--mode", "dark",
                "--type", "scheme-content",
                "--source-color-index", "0"
            ]
            try:
                res = subprocess.run(cmd, capture_output=True, text=True, timeout=1.5)
                if res.returncode == 0:
                    data = json.loads(res.stdout)
                    accent = data["colors"]["primary"]["dark"]["color"]
                    tmp_acc = f"{accent_path}.tmp.{os.getpid()}"
                    try:
                        with open(tmp_acc, "w") as f:
                            f.write(accent)
                        os.replace(tmp_acc, accent_path)
                    finally:
                        try:
                            if os.path.exists(tmp_acc):
                                os.unlink(tmp_acc)
                        except OSError:
                            pass
            except Exception:
                pass
    except Exception:
        thumb_path = full_path
        accent = "#c4bca6"

    title = os.path.splitext(entry)[0].replace("-", " ").replace("_", " ")
    return {
        "name": entry,
        "title": title,
        "path": full_path,
        "thumb": thumb_path,
        "accent": accent
    }

def main():
    os.makedirs(THUMB_DIR, exist_ok=True)
    candidates = []
    seen = set()
    for d in DIRS:
        if not os.path.isdir(d):
            continue
        try:
            for entry in sorted(os.listdir(d)):
                if entry.lower().endswith(EXTENSIONS):
                    full_path = os.path.join(d, entry)
                    if full_path in seen:
                        continue
                    seen.add(full_path)
                    candidates.append((entry, full_path))
        except Exception:
            pass

    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as executor:
        wallpapers = list(executor.map(process_wallpaper, candidates))

    print(json.dumps(wallpapers))

if __name__ == "__main__":
    main()
