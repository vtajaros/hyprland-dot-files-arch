#!/usr/bin/env python3
import os
import json
import hashlib
import subprocess
import concurrent.futures

DIRS = [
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
        if not os.path.exists(thumb_path):
            subprocess.run([
                "ffmpeg", "-loglevel", "error", "-y", "-i", full_path,
                "-frames:v", "1",
                "-vf", "scale=750:470:force_original_aspect_ratio=increase,crop=750:470",
                "-q:v", "2", thumb_path
            ], check=False)
        if not os.path.exists(thumb_path):
            thumb_path = full_path

        # Extract and cache Matugen primary dark accent color
        accent = "#c4bca6"
        if os.path.exists(accent_path):
            try:
                with open(accent_path, "r") as f:
                    accent = f.read().strip()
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
                    with open(accent_path, "w") as f:
                        f.write(accent)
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
