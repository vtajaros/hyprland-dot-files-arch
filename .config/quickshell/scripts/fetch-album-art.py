#!/usr/bin/env python3
"""Verify plasma-browser-integration artwork freshness and fetch album art via Deezer/iTunes."""
import hashlib
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request

UA = "QuickshellMedia/1.0"


def norm(s: str) -> str:
    return re.sub(r"[^a-z0-9]+", " ", (s or "").lower()).strip()


def primary_artist(artist: str) -> str:
    s = (artist or "").strip()
    s = re.split(r"\s*(?:,|feat\.?|ft\.?|&| x )\s*", s, maxsplit=1, flags=re.I)[0]
    return s.strip()


def strip_parens(s: str) -> str:
    return re.sub(r"\s*[\(\[].*?[\)\]]", "", s or "").strip()


def artist_matches(candidate: str, wanted_full: str, wanted_primary: str) -> bool:
    c = norm(candidate)
    if not c:
        return False
    wf = norm(wanted_full)
    wp = norm(wanted_primary)
    if wp and (c == wp or wp in c or c in wp):
        return True
    if wf and (c == wf or wf in c):
        return True
    return False


MAX_JSON_BYTES = 1 * 1024 * 1024
MAX_IMAGE_BYTES = 10 * 1024 * 1024


def fetch_json(url: str) -> dict:
    if urllib.parse.urlparse(url).scheme != "https":
        raise ValueError("Only HTTPS URLs are permitted")
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=5) as resp:
        raw = resp.read(MAX_JSON_BYTES + 1)
    if len(raw) > MAX_JSON_BYTES:
        raise ValueError("JSON response exceeded size limit")
    return json.loads(raw.decode("utf-8", errors="replace"))


def search_deezer(artist: str, album: str, title: str) -> str:
    p_artist = primary_artist(artist)
    clean_album = strip_parens(album)
    clean_title = strip_parens(title)
    a_norm = norm(p_artist)
    al_norm = norm(clean_album)
    t_norm = norm(clean_title)

    # 1. Album search when album metadata is known
    for alb_term in dict.fromkeys(x for x in (album, clean_album) if x):
        try:
            q = urllib.parse.urlencode({"q": f"{p_artist} {alb_term}", "limit": "8"})
            data = fetch_json(f"https://api.deezer.com/search/album?{q}")
            best_url = ""
            best_score = -1
            for item in data.get("data", []):
                ia = item.get("artist", {}).get("name", "")
                if not artist_matches(ia, artist, p_artist):
                    continue
                ial = norm(item.get("title", ""))
                score = 10
                if al_norm and ial == al_norm:
                    score += 8
                elif al_norm and (al_norm in ial or ial in al_norm):
                    score += 5
                if score > best_score:
                    url = item.get("cover_big") or item.get("cover_medium") or ""
                    if url:
                        best_score = score
                        best_url = url
            if best_url:
                return best_url
        except Exception:
            pass

    # 2. Track search fallback
    for t_term in dict.fromkeys(x for x in (title, clean_title) if x):
        try:
            q = urllib.parse.urlencode({"q": f"{p_artist} {t_term}", "limit": "8"})
            data = fetch_json(f"https://api.deezer.com/search?{q}")
            best_url = ""
            best_score = -1
            for item in data.get("data", []):
                ia = item.get("artist", {}).get("name", "")
                if not artist_matches(ia, artist, p_artist):
                    continue
                it = norm(item.get("title", ""))
                ial = norm(item.get("album", {}).get("title", ""))
                score = 10
                if t_norm and (it == t_norm or t_norm in it):
                    score += 5
                if al_norm and (ial == al_norm or al_norm in ial):
                    score += 6
                if score > best_score:
                    url = item.get("album", {}).get("cover_big") or item.get("album", {}).get("cover_medium") or ""
                    if url:
                        best_score = score
                        best_url = url
            if best_url:
                return best_url
        except Exception:
            pass
    return ""


def search_itunes(artist: str, album: str, title: str) -> str:
    p_artist = primary_artist(artist)
    clean_album = strip_parens(album)
    clean_title = strip_parens(title)
    al_norm = norm(clean_album)
    t_norm = norm(clean_title)

    queries = []
    if p_artist and clean_album:
        queries.append(("album", f"{p_artist} {clean_album}"))
    if p_artist and clean_title:
        queries.append(("song", f"{p_artist} {clean_title}"))

    for entity, term in queries:
        try:
            q = urllib.parse.urlencode({"term": term, "media": "music", "entity": entity, "limit": "10"})
            results = fetch_json(f"https://itunes.apple.com/search?{q}").get("results", [])
            best_url = ""
            best_score = -1
            for item in results:
                ia = item.get("artistName", "")
                if not artist_matches(ia, artist, p_artist):
                    continue
                ial = norm(item.get("collectionName", ""))
                it = norm(item.get("trackName", ""))
                score = 10
                if al_norm and (ial == al_norm or al_norm in ial):
                    score += 6
                if t_norm and (it == t_norm or t_norm in it):
                    score += 5
                if score > best_score:
                    art = item.get("artworkUrl100", "")
                    if art:
                        best_score = score
                        best_url = art.replace("100x100bb", "600x600bb")
            if best_url:
                return best_url
        except Exception:
            pass
    return ""


def download_image(url: str, cache_path: str) -> bool:
    if not url or not cache_path:
        return False
    if urllib.parse.urlparse(url).scheme != "https":
        return False
    cache_dir = os.path.dirname(cache_path)
    if cache_dir:
        os.makedirs(cache_dir, exist_ok=True)
    tmp_path = f"{cache_path}.tmp.{os.getpid()}"
    try:
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        with urllib.request.urlopen(req, timeout=8) as resp:
            data = resp.read(MAX_IMAGE_BYTES + 1)
        if len(data) < 1000 or len(data) > MAX_IMAGE_BYTES:
            return False
        with open(tmp_path, "wb") as f:
            f.write(data)
        os.replace(tmp_path, cache_path)
        return True
    except Exception:
        try:
            if os.path.exists(tmp_path):
                os.unlink(tmp_path)
        except Exception:
            pass
        return False


def main() -> int:
    if len(sys.argv) < 9:
        print("MISS|")
        return 0

    artist, album, title, cache_path, pbi_path, prev_sha1, same_album_flag, pos_str = sys.argv[1:9]
    try:
        pos_sec = float(pos_str)
    except ValueError:
        pos_sec = -1.0

    # 1. Check plasma-browser-integration temp artwork freshness if present
    if pbi_path and os.path.isfile(pbi_path):
        try:
            with open(pbi_path, "rb") as f:
                raw_bytes = f.read()
            if len(raw_bytes) > 500:
                sha1 = hashlib.sha1(raw_bytes).hexdigest()
                age = time.time() - os.path.getmtime(pbi_path)
                unchanged_across_albums = (same_album_flag != "1") and bool(prev_sha1) and (sha1 == prev_sha1)
                too_old_for_track = (pos_sec >= 0.0) and (age > max(pos_sec + 45.0, 90.0))
                if not unchanged_across_albums and not too_old_for_track:
                    print(f"FRESH|{sha1}")
                    return 0
        except Exception:
            pass

    # 2. Check cached web cover art
    if cache_path and os.path.isfile(cache_path) and os.path.getsize(cache_path) > 1000:
        print(f"WEB|{cache_path}")
        return 0

    if not artist or (not album and not title):
        print("MISS|")
        return 0

    # 3. Fetch clean album art from Deezer (primary) or iTunes (fallback)
    art_url = search_deezer(artist, album, title) or search_itunes(artist, album, title)
    if art_url and download_image(art_url, cache_path):
        print(f"WEB|{cache_path}")
        return 0

    print("MISS|")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
