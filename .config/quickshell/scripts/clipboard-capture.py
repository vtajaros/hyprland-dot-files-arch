#!/usr/bin/env python3
"""Read current Wayland clipboard content or hash an image file for Quickshell Clipboard."""

import hashlib
import json
import os
import struct
import subprocess
import sys

IMAGE_MIMES = [
    ("image/png", "png"),
    ("image/jpeg", "jpg"),
    ("image/webp", "webp"),
    ("image/bmp", "bmp"),
]
TEXT_MIMES = [
    "text/plain;charset=utf-8",
    "text/plain",
]
MAX_IMAGE_BYTES = 20 * 1024 * 1024
MAX_TEXT_CHARS = 65536
MAX_TEXT_BYTES = MAX_TEXT_CHARS * 4
PREVIEW_CHARS = 400
CHUNK_BYTES = 65536


def png_dimensions(data: bytes) -> tuple[int, int]:
    """Extract (width, height) from a PNG IHDR chunk without external libraries."""
    if len(data) >= 24 and data[:8] == b"\x89PNG\r\n\x1a\n" and data[12:16] == b"IHDR":
        w, h = struct.unpack(">II", data[16:24])
        return int(w), int(h)
    return 0, 0


def handle_hash_file(path: str) -> int:
    if not path or not os.path.isfile(path):
        return 0
    h = hashlib.sha256()
    header = b""
    try:
        with open(path, "rb") as f:
            while True:
                chunk = f.read(CHUNK_BYTES)
                if not chunk:
                    break
                if len(header) < 24:
                    header += chunk[: 24 - len(header)]
                h.update(chunk)
    except OSError:
        return 0
    digest = h.hexdigest()
    w, h_px = png_dimensions(header)
    print(json.dumps({"hash": digest, "width": w, "height": h_px}, ensure_ascii=False))
    return 0


def _read_wl_paste(args: list[str], max_bytes: int, timeout: float) -> bytes | None:
    try:
        proc = subprocess.Popen(
            ["wl-paste", *args],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
        )
    except OSError:
        return None

    chunks: list[bytes] = []
    total = 0
    try:
        assert proc.stdout is not None
        while total <= max_bytes:
            chunk = proc.stdout.read(CHUNK_BYTES)
            if not chunk:
                break
            total += len(chunk)
            chunks.append(chunk)
        if total > max_bytes:
            proc.kill()
            proc.wait(timeout=1)
            return None
        rc = proc.wait(timeout=timeout)
        if rc != 0:
            return None
        return b"".join(chunks)
    except (OSError, subprocess.SubprocessError):
        try:
            proc.kill()
            proc.wait(timeout=1)
        except Exception:
            pass
        return None


def handle_clipboard_capture() -> int:
    try:
        res = subprocess.run(
            ["wl-paste", "--list-types"],
            capture_output=True,
            text=True,
            timeout=2,
        )
    except (OSError, subprocess.SubprocessError):
        return 0

    if res.returncode != 0 or not res.stdout.strip():
        return 0

    raw_types = [line.strip() for line in res.stdout.splitlines() if line.strip()]
    lower_map = {t.lower(): t for t in raw_types}

    if "x-kde-passwordmanagerhint" in lower_map:
        return 0

    chosen_image = None
    for mime, ext in IMAGE_MIMES:
        if mime in lower_map:
            chosen_image = (lower_map[mime], mime, ext)
            break

    chosen_text = None
    for mime in TEXT_MIMES:
        if mime in lower_map:
            chosen_text = lower_map[mime]
            break

    if chosen_image is not None and chosen_text is None:
        raw_mime, canonical_mime, ext = chosen_image
        data = _read_wl_paste(["--type", raw_mime], MAX_IMAGE_BYTES, 3)
        if not data or len(data) > MAX_IMAGE_BYTES:
            return 0

        digest = hashlib.sha256(data).hexdigest()
        images_dir = os.path.join(
            os.path.expanduser("~"), ".cache", "quickshell", "clipboard", "images"
        )
        os.makedirs(images_dir, exist_ok=True)
        out_path = os.path.join(images_dir, f"{digest[:16]}.{ext}")
        if not os.path.exists(out_path):
            tmp_path = f"{out_path}.tmp.{os.getpid()}"
            try:
                with open(tmp_path, "wb") as f:
                    f.write(data)
                os.replace(tmp_path, out_path)
            except OSError:
                return 0
            finally:
                try:
                    if os.path.exists(tmp_path):
                        os.unlink(tmp_path)
                except OSError:
                    pass

        w, h = png_dimensions(data) if canonical_mime == "image/png" else (0, 0)
        print(
            json.dumps(
                {
                    "kind": "image",
                    "hash": digest,
                    "path": out_path,
                    "mime": canonical_mime,
                    "width": w,
                    "height": h,
                },
                ensure_ascii=False,
            )
        )
        return 0

    if chosen_text is not None:
        raw_txt = _read_wl_paste(["--no-newline", "--type", chosen_text], MAX_TEXT_BYTES, 2)
        if not raw_txt:
            return 0

        text = raw_txt.decode("utf-8", errors="replace")
        if text.strip() == "":
            return 0

        if len(text) > MAX_TEXT_CHARS:
            text = text[:MAX_TEXT_CHARS]

        digest = hashlib.sha256(text.encode("utf-8")).hexdigest()
        line_count = text.count("\n") + 1
        char_count = len(text)
        preview = text[:PREVIEW_CHARS]

        print(
            json.dumps(
                {
                    "kind": "text",
                    "hash": digest,
                    "text": text,
                    "preview": preview,
                    "lineCount": line_count,
                    "charCount": char_count,
                },
                ensure_ascii=False,
            )
        )
        return 0

    return 0


def main() -> int:
    if len(sys.argv) >= 3 and sys.argv[1] == "--hash-file":
        return handle_hash_file(sys.argv[2])
    return handle_clipboard_capture()


if __name__ == "__main__":
    sys.exit(main())
