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


_SUFFIX_RE = re.compile(
    r"\s+-\s+(?:(?:\d{4}\s+)?remaster(?:ed)?(?:\s+\d{4})?(?:\s+version)?|"
    r"single\s+version|album\s+version|radio\s+edit|bonus\s+track|"
    r"acoustic(?:\s+version)?|live(?:\s+version)?|mono|stereo|explicit|clean|"
    r"demo|(?:feat\.?|ft\.?)\s+.*)$",
    re.I,
)


def strip_track_suffixes(s: str) -> str:
    return _SUFFIX_RE.sub("", strip_parens(s)).strip()


_VARIANT_WORDS = ("remix", "live", "acoustic", "karaoke", "instrumental", "tribute")
_COMPILATION_WORDS = ("greatest hits", "greatest hitz", "best of", "anthology")


def _title_match_bonus(wanted_norm: str, cand_norm: str, wanted_raw: str) -> int:
    if not wanted_norm or not cand_norm:
        return 0
    score = 0
    raw_norm = norm(strip_parens(wanted_raw))
    if raw_norm and cand_norm == raw_norm:
        score += 14
    elif cand_norm == wanted_norm:
        score += 10
    elif wanted_norm in cand_norm:
        score += 4
    wanted_lower = (wanted_raw or "").lower()
    for word in _VARIANT_WORDS:
        if word in cand_norm and word not in wanted_lower:
            score -= 6
    return score


def _album_penalty(album_norm: str, wanted_album_norm: str) -> int:
    if wanted_album_norm or not album_norm:
        return 0
    for word in _COMPILATION_WORDS:
        if word in album_norm:
            return -2
    return 0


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


def _search_deezer_albums(artist: str, p_artist: str, album: str, clean_album: str, al_norm: str) -> tuple[str, str, int]:
    for alb_term in dict.fromkeys(x for x in (album, clean_album) if x):
        try:
            q = urllib.parse.urlencode({"q": f"{p_artist} {alb_term}", "limit": "8"})
            data = fetch_json(f"https://api.deezer.com/search/album?{q}")
            best: tuple[int, str, str] = (-1, "", "")
            for item in data.get("data", []):
                if not artist_matches(item.get("artist", {}).get("name", ""), artist, p_artist):
                    continue
                alb_title = (item.get("title") or "").strip()
                ial = norm(alb_title)
                score = 10
                if al_norm and ial == al_norm:
                    score += 8
                elif al_norm and (al_norm in ial or ial in al_norm):
                    score += 5
                url = item.get("cover_big") or item.get("cover_medium") or ""
                if url and score > best[0]:
                    best = (score, url, alb_title)
            if best[1]:
                return best[1], best[2], 0
        except Exception:
            pass
    return "", "", 0


def _search_deezer_tracks(artist: str, p_artist: str, album: str, al_norm: str, title: str, clean_title: str, t_norm: str) -> tuple[str, str, int]:
    for t_term in dict.fromkeys(x for x in (title, strip_parens(title), clean_title) if x):
        try:
            q = urllib.parse.urlencode({"q": f"{p_artist} {t_term}", "limit": "8"})
            data = fetch_json(f"https://api.deezer.com/search?{q}")
            best: tuple[int, str, str, int] = (-999, "", "", 0)
            for item in data.get("data", []):
                if not artist_matches(item.get("artist", {}).get("name", ""), artist, p_artist):
                    continue
                it = norm(item.get("title", ""))
                alb_obj = item.get("album", {}) or {}
                alb_title = (alb_obj.get("title") or "").strip()
                ial = norm(alb_title)
                score = 10 + _title_match_bonus(t_norm, it, title) + _album_penalty(ial, al_norm)
                if al_norm and (ial == al_norm or al_norm in ial):
                    score += 6
                url = alb_obj.get("cover_big") or alb_obj.get("cover_medium") or ""
                dur = int(item.get("duration") or 0)
                if (url or dur > 0) and score > best[0]:
                    best = (score, url, alb_title, dur)
            if best[1] or best[3] > 0:
                return best[1], best[2], best[3]
        except Exception:
            pass
    return "", "", 0


def search_deezer(artist: str, album: str, title: str, prefer_track: bool = False) -> tuple[str, str, int]:
    p_artist = primary_artist(artist)
    clean_album = strip_parens(album)
    clean_title = strip_track_suffixes(title)
    al_norm = norm(clean_album)
    t_norm = norm(clean_title)

    if not prefer_track and album:
        res = _search_deezer_albums(artist, p_artist, album, clean_album, al_norm)
        if res[0]:
            return res

    res = _search_deezer_tracks(artist, p_artist, album, al_norm, title, clean_title, t_norm)
    if res[0] or res[2] > 0:
        return res

    if album:
        return _search_deezer_albums(artist, p_artist, album, clean_album, al_norm)
    return "", "", 0


def search_itunes(artist: str, album: str, title: str, prefer_track: bool = False) -> tuple[str, str, int]:
    p_artist = primary_artist(artist)
    clean_album = strip_parens(album)
    clean_title = strip_track_suffixes(title)
    al_norm = norm(clean_album)
    t_norm = norm(clean_title)

    queries = []
    if not prefer_track and p_artist and clean_album:
        queries.append(("album", f"{p_artist} {clean_album}"))
    if p_artist and clean_title:
        queries.append(("song", f"{p_artist} {clean_title}"))
    if prefer_track and p_artist and clean_album:
        queries.append(("album", f"{p_artist} {clean_album}"))

    for entity, term in queries:
        try:
            q = urllib.parse.urlencode({"term": term, "media": "music", "entity": entity, "limit": "10"})
            results = fetch_json(f"https://itunes.apple.com/search?{q}").get("results", [])
            best: tuple[int, str, str, int] = (-999, "", "", 0)
            for item in results:
                if not artist_matches(item.get("artistName", ""), artist, p_artist):
                    continue
                alb_title = (item.get("collectionName") or "").strip()
                ial = norm(alb_title)
                it = norm(item.get("trackName", ""))
                score = 10 + _title_match_bonus(t_norm, it, title) + _album_penalty(ial, al_norm)
                if al_norm and (ial == al_norm or al_norm in ial):
                    score += 6
                art = item.get("artworkUrl100", "")
                url = art.replace("100x100bb", "600x600bb") if art else ""
                dur_ms = int(item.get("trackTimeMillis") or 0)
                dur = round(dur_ms / 1000.0) if dur_ms > 0 else 0
                if (url or dur > 0) and score > best[0]:
                    best = (score, url, alb_title, dur)
            if best[1] or best[3] > 0:
                return best[1], best[2], best[3]
        except Exception:
            pass
    return "", "", 0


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


def _meta_cache_path(cache_path: str) -> str:
    return f"{cache_path}.meta.json" if cache_path else ""


def _load_cached_meta(cache_path: str) -> dict:
    meta_path = _meta_cache_path(cache_path)
    if not meta_path or not os.path.isfile(meta_path):
        return {}
    try:
        with open(meta_path, "r", encoding="utf-8") as f:
            data = json.load(f)
        if isinstance(data, dict):
            return {
                "album": str(data.get("album") or "").strip(),
                "duration": int(data.get("duration") or 0),
            }
    except Exception:
        pass
    return {}


def _save_cached_meta(cache_path: str, found_album: str, duration: int) -> None:
    meta_path = _meta_cache_path(cache_path)
    if not meta_path or (not found_album and duration <= 0):
        return
    try:
        cache_dir = os.path.dirname(meta_path)
        if cache_dir:
            os.makedirs(cache_dir, exist_ok=True)
        tmp_path = f"{meta_path}.tmp.{os.getpid()}"
        with open(tmp_path, "w", encoding="utf-8") as f:
            json.dump({"album": found_album, "duration": duration}, f)
        os.replace(tmp_path, meta_path)
    except Exception:
        pass


def _lookup_catalog(artist: str, album: str, title: str, prefer_track: bool) -> tuple[str, str, int]:
    art_url, found_album, duration = search_deezer(artist, album, title, prefer_track=prefer_track)
    if not art_url and not found_album and duration <= 0:
        return search_itunes(artist, album, title, prefer_track=prefer_track)
    if prefer_track and duration <= 0:
        it_art, it_album, it_dur = search_itunes(artist, album, title, prefer_track=True)
        if it_dur > 0:
            duration = it_dur
        if not found_album and it_album:
            found_album = it_album
        if not art_url and it_art:
            art_url = it_art
    return art_url, found_album, duration


def _emit_meta(found_album: str, duration: int) -> None:
    if found_album or duration > 0:
        print(f"META|{json.dumps({'album': found_album, 'duration': duration})}")


def main() -> int:
    if len(sys.argv) < 9:
        print("MISS|")
        return 0

    artist, album, title, cache_path, pbi_path, prev_sha1, same_album_flag, pos_str = sys.argv[1:9]
    need_meta = len(sys.argv) >= 10 and sys.argv[9] == "1"
    try:
        pos_sec = float(pos_str)
    except ValueError:
        pos_sec = -1.0

    # 1. Check plasma-browser-integration temp artwork freshness if present
    pbi_fresh_sha1 = ""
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
                    pbi_fresh_sha1 = sha1
        except Exception:
            pass

    if pbi_fresh_sha1 and not need_meta:
        print(f"FRESH|{pbi_fresh_sha1}")
        return 0

    # 2. Check cached web cover art & metadata sidecar
    has_cached_art = bool(cache_path and os.path.isfile(cache_path) and os.path.getsize(cache_path) > 1000)
    cached_meta = _load_cached_meta(cache_path) if need_meta else {}
    meta_satisfied = (not need_meta) or (
        (bool(album) or bool(cached_meta.get("album"))) and int(cached_meta.get("duration") or 0) > 0
    )

    if pbi_fresh_sha1 and meta_satisfied:
        print(f"FRESH|{pbi_fresh_sha1}")
        _emit_meta(cached_meta.get("album", ""), int(cached_meta.get("duration") or 0))
        return 0

    if not pbi_fresh_sha1 and has_cached_art and meta_satisfied:
        print(f"WEB|{cache_path}")
        if need_meta:
            _emit_meta(cached_meta.get("album", ""), int(cached_meta.get("duration") or 0))
        return 0

    if not artist or (not album and not title):
        print(f"FRESH|{pbi_fresh_sha1}" if pbi_fresh_sha1 else "MISS|")
        return 0

    # 3. Fetch clean album art and track metadata from Deezer (primary) or iTunes (fallback)
    art_url, found_album, duration = _lookup_catalog(artist, album, title, prefer_track=need_meta or not album)
    if found_album or duration > 0:
        _save_cached_meta(cache_path, found_album, duration)

    if pbi_fresh_sha1:
        print(f"FRESH|{pbi_fresh_sha1}")
        _emit_meta(found_album, duration)
        return 0

    if has_cached_art:
        print(f"WEB|{cache_path}")
        _emit_meta(found_album, duration)
        return 0

    if art_url and download_image(art_url, cache_path):
        print(f"WEB|{cache_path}")
        _emit_meta(found_album, duration)
        return 0

    print("MISS|")
    _emit_meta(found_album, duration)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
