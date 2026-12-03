pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "."

Singleton {
    id: root

    // Bind top-level property so Quickshell.Services.Mpris initializes its D-Bus watcher immediately
    readonly property var rawPlayers: (Mpris.players && Mpris.players.values) ? Mpris.players.values : []

    readonly property string homeDir: Quickshell.env("HOME") || (Quickshell.env("USER") ? ("/home/" + Quickshell.env("USER")) : "")
    readonly property string artCacheDir: homeDir + "/.cache/quickshell/art"
    readonly property string albumArtScript: homeDir + "/.config/quickshell/scripts/fetch-album-art.py"
    readonly property string localThumbScript: homeDir + "/.config/quickshell/scripts/resolve-local-thumbnail.py"
    readonly property int _maxCacheEntries: 200
    readonly property int _failedWebTtlMs: 300000
    property var resolvedLocalArt: ({})
    property var failedLocalArt: ({})
    property var failedRawArtUrls: ({})
    property string pendingArtSource: ""
    property string pendingArtRawUrl: ""
    property string pendingArtCache: ""

    function _encodeFileUrl(p) {
        return "file://" + String(p || "").split("/").map(function(seg) {
            return encodeURIComponent(seg);
        }).join("/");
    }

    function _pruneMap(obj, key, val) {
        var next = Object.assign({}, obj || {});
        if (key !== undefined && key !== null) {
            next[key] = val;
        }
        var keys = Object.keys(next);
        if (keys.length > root._maxCacheEntries) {
            var dropCount = keys.length - root._maxCacheEntries;
            for (var i = 0; i < dropCount; i++) {
                delete next[keys[i]];
            }
        }
        return next;
    }

    property var resolvedWebArt: ({})
    property var resolvedWebMeta: ({})
    property var failedWebArt: ({})
    property var staleRawArtKeys: ({})
    property var _pendingWebReq: null
    property string _lastAlbumKey: ""
    property string _lastValidPbiSha1: ""
    property int artRevision: 0

    property string manualPlayerKey: ""
    property bool userPinned: false
    property var _lastPlayingKeys: ({})

    // Post-seek lockout state (1.2s window so stale position updates never roll back the slider knob)
    property double _seekingLockoutUntil: 0
    property double _lockedPosition: 0
    property double _lastTickMs: 0
    property real displayPosition: 0

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.artCacheDir]);
        _scheduleArtResolve();
    }

    function _playerShortName(p) {
        if (!p) return "";
        var dbus = String(p.dbusName || "");
        var prefix = "org.mpris.MediaPlayer2.";
        if (dbus.indexOf(prefix) === 0) {
            return dbus.slice(prefix.length);
        }
        return String(p.identity || "").toLowerCase();
    }

    function _playerBaseName(p) {
        var shortName = _playerShortName(p);
        if (!shortName) return "";
        return shortName.split(".")[0].toLowerCase();
    }

    function _matchBrowserOrPlayer(text) {
        var s = String(text || "");
        if (!s) return null;
        if (/brave/i.test(s)) return { key: "brave", name: "Brave", icon: "\uDB81\uDD9F", isBrowser: true }; // 󰖟
        if (/vivaldi/i.test(s)) return { key: "vivaldi", name: "Vivaldi", icon: "\uDB81\uDD9F", isBrowser: true };
        if (/opera/i.test(s)) return { key: "opera", name: "Opera", icon: "\uDB81\uDD9F", isBrowser: true };
        if (/(?:microsoft-?edge|msedge|\bedge\b)/i.test(s)) return { key: "edge", name: "Edge", icon: "\uDB80\uDDE9", isBrowser: true }; // 󰇩
        if (/(?:zen-?browser|\bzen\b)/i.test(s)) return { key: "zen", name: "Zen", icon: "\uDB80\uDE39", isBrowser: true };
        if (/librewolf/i.test(s)) return { key: "librewolf", name: "LibreWolf", icon: "\uDB80\uDE39", isBrowser: true };
        if (/waterfox/i.test(s)) return { key: "waterfox", name: "Waterfox", icon: "\uDB80\uDE39", isBrowser: true };
        if (/(?:firefox|mozilla)/i.test(s)) return { key: "firefox", name: "Firefox", icon: "\uDB80\uDE39", isBrowser: true }; // 󰈹
        if (/(?:google-?chrome|\bchrome\b)/i.test(s)) return { key: "chrome", name: "Chrome", icon: "\uDB80\uDEAF", isBrowser: true }; // 󰊯
        if (/chromium/i.test(s)) return { key: "chromium", name: "Chromium", icon: "\uDB80\uDEAF", isBrowser: true }; // 󰊯
        if (/spotify/i.test(s)) return { key: "spotify", name: "Spotify", icon: "\uDB81\uDCC7", isBrowser: false }; // 󰓇
        if (/\bmpv\b/i.test(s)) return { key: "mpv", name: "mpv", icon: "\uDB81\uDC39", isBrowser: false }; // 󰐹
        if (/\bvlc\b/i.test(s)) return { key: "vlc", name: "VLC", icon: "\uDB81\uDD7C", isBrowser: false }; // 󰕼
        return null;
    }

    function _detectPlayerInfo(p) {
        if (!p) {
            return { key: "", name: "No Player", icon: "\uDB80\uDF86", isBrowser: false, isPbi: false };
        }
        var base = _playerBaseName(p);
        var isPbi = base.indexOf("plasma-browser-integration") !== -1;
        var desktopEntry = String(p.desktopEntry || "");
        var identity = String(p.identity || "");

        // 1. Check authoritative MPRIS DesktopEntry and Identity first (e.g. Brave vs Firefox)
        var matched = _matchBrowserOrPlayer(desktopEntry) || _matchBrowserOrPlayer(identity);

        // 2. Fall back to D-Bus short/base name if not generic plasma-browser-integration
        if (!matched && !isPbi) {
            matched = _matchBrowserOrPlayer(_playerShortName(p));
        }

        if (matched) {
            return {
                key: matched.key,
                name: matched.name,
                icon: matched.icon,
                isBrowser: matched.isBrowser,
                isPbi: isPbi
            };
        }

        if (isPbi) {
            return { key: "browser", name: "Browser", icon: "\uDB81\uDD9F", isBrowser: true, isPbi: true };
        }

        var fallbackName = identity || (base ? (base.charAt(0).toUpperCase() + base.slice(1)) : "Player");
        return { key: base || fallbackName.toLowerCase(), name: fallbackName, icon: "\uDB80\uDF86", isBrowser: false, isPbi: false };
    }

    function _decodeLocalPath(url) {
        if (!url) return "";
        var s = String(url).trim();
        if (s.indexOf("file://") === 0) {
            try {
                return decodeURIComponent(s.slice(7));
            } catch (e) {
                return s.slice(7);
            }
        }
        if (s.indexOf("/") === 0) {
            return s;
        }
        return "";
    }

    function _hashString(str) {
        var s = String(str || "");
        var h1 = 0x811c9dc5;
        for (var i = 0; i < s.length; i++) {
            h1 ^= s.charCodeAt(i);
            h1 = Math.imul(h1, 0x01000193) >>> 0;
        }
        return ("00000000" + h1.toString(16)).slice(-8);
    }

    function _cacheFileForLocalPath(localPath) {
        if (!localPath) return "";
        var slashIdx = localPath.lastIndexOf("/");
        var base = slashIdx >= 0 ? localPath.slice(slashIdx + 1) : localPath;
        var safePrefix = base.replace(/\.[^.]+$/, "").replace(/[^A-Za-z0-9_-]/g, "_").replace(/_+/g, "_").replace(/^_|_$/g, "").slice(0, 24);
        var hash = _hashString(localPath);
        return root.artCacheDir + "/" + (safePrefix ? (safePrefix + "_" + hash) : hash) + ".jpg";
    }

    function _extractYoutubeId(text) {
        var s = String(text || "");
        if (!s) return "";
        var urlMatch = s.match(/(?:youtube\.com\/(?:watch\?.*?v=|shorts\/|embed\/)|youtu\.be\/)([A-Za-z0-9_-]{11})/);
        if (urlMatch && urlMatch[1]) return urlMatch[1];
        var bracketMatch = s.match(/\[([A-Za-z0-9_-]{11})\](?:\.[A-Za-z0-9]{2,5})?(?:\s*-\s*mpv)?$/i)
            || s.match(/\[([A-Za-z0-9_-]{11})\]/);
        if (bracketMatch && bracketMatch[1]) return bracketMatch[1];
        return "";
    }

    function _cleanLocalAndYtdlpMetadata(rawTitle, rawArtist, url) {
        var t = String(rawTitle || "").trim();
        var a = String(rawArtist || "").trim();

        // Strip trailing " - mpv" window suffix if present
        t = t.replace(/\s+-\s+mpv$/i, "").trim();

        // Strip video/audio file extensions (.webm, .mp4, .mkv, .mp3, .flac, .m4a, .opus, .ogg, .wav)
        t = t.replace(/\.(webm|mp4|mkv|mp3|flac|m4a|opus|ogg|wav|avi|mov)$/i, "").trim();

        // Strip trailing yt-dlp bracketed 11-char ID (e.g. " [dFl9KIX1WpU]")
        t = t.replace(/\s*\[[A-Za-z0-9_-]{11}\]$/g, "").trim();

        // Strip leading tags like "[MV] ", "[M/V] ", "[Official Video] ", "[Official Music Video] "
        t = t.replace(/^\[(?:MV|M\/V|Official\s+Music\s+Video|Official\s+Video|Official\s+Audio|Lyric\s+Video|Performance\s+Video|Special\s+Clip)\]\s*/i, "").trim();

        var isGenericArtist = !a || a.toLowerCase().indexOf("local media") === 0;
        if (isGenericArtist) {
            if (t.indexOf(" - ") !== -1 && t.toLowerCase().indexOf(" - playlist by ") === -1) {
                var dashParts = t.split(" - ");
                a = dashParts[0].trim();
                t = dashParts.slice(1).join(" - ").trim();
            } else if (t.indexOf(" _ ") !== -1) {
                var underParts = t.split(" _ ");
                a = underParts[0].trim();
                t = underParts.slice(1).join(" _ ").trim();
            }
        }

        return { title: t, artist: a };
    }

    function _cleanTitleFromUrl(url) {
        var localPath = _decodeLocalPath(url);
        if (!localPath) return "";
        var slashIdx = localPath.lastIndexOf("/");
        return slashIdx >= 0 ? localPath.slice(slashIdx + 1) : localPath;
    }

    function _isUrlLikeAlbum(album, pageUrl) {
        var s = String(album || "").trim();
        if (!s) return false;
        if (/^(?:https?:\/\/|about:|file:\/\/|data:)/i.test(s)) return true;
        if (pageUrl && s.toLowerCase() === String(pageUrl).trim().toLowerCase()) return true;
        if (/^(?:[a-z0-9-]+\.)+(?:com|org|net|io|tv|fm|co|edu|gov|app|dev|music)(?:[/:?#].*)?$/i.test(s)) return true;
        return false;
    }

    function _extractTrackMeta(p) {
        if (!p) {
            return { title: "", artist: "", album: "", url: "", localPath: "", ytId: "", rawArtUrl: "" };
        }
        var meta = p.metadata || {};
        var url = String(meta["xesam:url"] || "").trim();
        var rawTitle = String(p.trackTitle || meta["xesam:title"] || "").trim();
        var rawArtist = String(p.trackArtist || meta["xesam:artist"] || "").trim();
        var rawAlbum = String(p.trackAlbum || meta["xesam:album"] || "").trim();
        var rawArtUrl = String(p.trackArtUrl || meta["mpris:artUrl"] || "").trim();
        var localPath = _decodeLocalPath(url);

        if (_isUrlLikeAlbum(rawAlbum, url)) {
            rawAlbum = "";
        }

        var fileNameStem = _cleanTitleFromUrl(url);
        if (!rawTitle && fileNameStem) {
            rawTitle = fileNameStem;
        }

        // Capture YouTube ID from URL, raw title, or filename before stripping
        var ytId = _extractYoutubeId(url) || _extractYoutubeId(rawTitle) || _extractYoutubeId(fileNameStem);

        // Clean Spotify web tab titles ("Title • Artist" or "... | Spotify") when artist is empty
        var isSpotify = _detectPlayerInfo(p).key === "spotify"
            || url.toLowerCase().indexOf("spotify") !== -1
            || rawTitle.toLowerCase().indexOf(" | spotify") !== -1;
        if (!rawArtist && isSpotify) {
            var hadSpotifySuffix = rawTitle.indexOf(" | Spotify") !== -1;
            var clean = hadSpotifySuffix ? rawTitle.replace(" | Spotify", "").trim() : rawTitle;
            var lowerClean = clean.toLowerCase();
            if (clean.indexOf(" • ") !== -1 && lowerClean.indexOf(" - playlist by ") === -1) {
                var bulletParts = clean.split(" • ");
                rawTitle = bulletParts[0].trim();
                rawArtist = bulletParts.slice(1).join(" • ").trim();
            } else if (hadSpotifySuffix) {
                if (lowerClean.indexOf(" - playlist by ") === -1 && clean.indexOf(" - ") !== -1) {
                    var dashParts = clean.split(" - ");
                    rawTitle = dashParts[0].trim();
                    rawArtist = dashParts.slice(1).join(" - ").trim();
                } else {
                    rawTitle = clean;
                }
            }
        }

        // Apply smart yt-dlp & local filename cleanup
        var cleaned = _cleanLocalAndYtdlpMetadata(rawTitle, rawArtist, url);
        rawTitle = cleaned.title;
        rawArtist = cleaned.artist;

        var info = _detectPlayerInfo(p);
        if (!rawTitle && !rawArtist && info.name) {
            rawTitle = info.name;
        }

        return {
            title: rawTitle,
            artist: rawArtist,
            album: rawAlbum,
            url: url,
            localPath: localPath,
            ytId: ytId,
            rawArtUrl: rawArtUrl
        };
    }

    // Score candidate player matching mpris-marquee.py:
    // Playing (+1000), Paused (+500), spotify/mpv/vlc (+300), plasma-browser-integration (+250),
    // firefox/chrome/chromium/brave (+50), has artist (+200), non-trivial title (+50), " - playlist by " (-400).
    function candidateScore(p) {
        if (!p) return -9999;
        var score = 0;
        if (p.playbackState === MprisPlaybackState.Playing || p.isPlaying) {
            score += 1000;
        } else if (p.playbackState === MprisPlaybackState.Paused) {
            score += 500;
        }

        var base = _playerBaseName(p);
        var info = _detectPlayerInfo(p);
        if (info.key === "spotify" || info.key === "mpv" || info.key === "vlc") {
            score += 300;
        } else if (info.isPbi) {
            score += 250;
        } else if (info.isBrowser) {
            score += 50;
        }

        var meta = _extractTrackMeta(p);
        if (meta.artist) {
            score += 200;
        }
        var lowerTitle = meta.title.toLowerCase();
        if (lowerTitle.indexOf(" - playlist by ") !== -1) {
            score -= 400;
        } else if (meta.title && lowerTitle !== base && lowerTitle !== info.key) {
            score += 50;
        }

        return score;
    }

    // Deduplicated and scored list of players
    readonly property var players: {
        var list = root.rawPlayers || [];
        if (list.length === 0) return [];

        // 1. Deduplicate bare instance aliases (e.g. discard bare 'vlc' when 'vlc.instanceN' exists)
        var instanceBases = {};
        for (var i = 0; i < list.length; i++) {
            var sn = _playerShortName(list[i]);
            if (sn.indexOf(".") !== -1) {
                instanceBases[sn.split(".")[0].toLowerCase()] = true;
            }
        }
        var dedup = [];
        for (var j = 0; j < list.length; j++) {
            var p = list[j];
            var shortName = _playerShortName(p);
            if (shortName.indexOf(".") === -1 && instanceBases[shortName.toLowerCase()]) {
                continue;
            }
            dedup.push(p);
        }
        if (dedup.length === 0) dedup = list.slice();

        // 2. Hide a raw browser MPRIS entry only when plasma-browser-integration represents that same browser
        var pbiBrowserKeys = {};
        var hasPbiBrowser = false;
        for (var k = 0; k < dedup.length; k++) {
            var pInfo = _detectPlayerInfo(dedup[k]);
            if (pInfo.isPbi && pInfo.isBrowser && pInfo.key !== "browser") {
                pbiBrowserKeys[pInfo.key] = true;
                hasPbiBrowser = true;
            }
        }
        if (hasPbiBrowser) {
            var withoutDuplicateBrowsers = [];
            for (var m = 0; m < dedup.length; m++) {
                var dInfo = _detectPlayerInfo(dedup[m]);
                if (!dInfo.isPbi && dInfo.isBrowser && pbiBrowserKeys[dInfo.key]) {
                    continue;
                }
                withoutDuplicateBrowsers.push(dedup[m]);
            }
            if (withoutDuplicateBrowsers.length > 0) {
                dedup = withoutDuplicateBrowsers;
            }
        }

        // 3. Sort by candidateScore descending
        var sorted = dedup.slice();
        sorted.sort(function(a, b) {
            return root.candidateScore(b) - root.candidateScore(a);
        });
        return sorted;
    }

    readonly property int playerCount: players.length
    readonly property bool hasPlayer: players.length > 0

    // Watch for newly playing players so we automatically switch to a player that transitions to Playing
    onPlayersChanged: _checkAutoSwitch()

    function _checkAutoSwitch() {
        var list = root.players;
        var currentPlaying = {};
        var newlyPlayingKey = "";
        for (var i = 0; i < list.length; i++) {
            var p = list[i];
            var key = String(p.dbusName || "");
            var isPl = (p.playbackState === MprisPlaybackState.Playing || p.isPlaying);
            if (isPl) {
                currentPlaying[key] = true;
                if (!root._lastPlayingKeys[key] && !newlyPlayingKey) {
                    newlyPlayingKey = key;
                }
            }
        }
        root._lastPlayingKeys = currentPlaying;
        if (newlyPlayingKey) {
            root.manualPlayerKey = newlyPlayingKey;
            root.userPinned = false;
        }
    }

    readonly property var activePlayer: {
        var list = root.players;
        if (list.length === 0) return null;

        if (root.manualPlayerKey) {
            for (var i = 0; i < list.length; i++) {
                if (String(list[i].dbusName || "") === root.manualPlayerKey) {
                    var mp = list[i];
                    var mpPlaying = (mp.playbackState === MprisPlaybackState.Playing || mp.isPlaying);
                    if (root.userPinned || mpPlaying) {
                        return mp;
                    }
                    break;
                }
            }
        }

        return list[0];
    }

    onActivePlayerChanged: {
        _seekingLockoutUntil = 0;
        _syncPositionFromPlayer(true);
        _ensureLocalArtwork();
        _scheduleArtResolve();
    }

    function cyclePlayer() {
        var list = root.players;
        if (list.length <= 1) return;
        var cur = root.activePlayer;
        var idx = -1;
        for (var i = 0; i < list.length; i++) {
            if (list[i] === cur) {
                idx = i;
                break;
            }
        }
        var nextPlayer = list[(idx + 1) % list.length];
        root.manualPlayerKey = String(nextPlayer.dbusName || "");
        root.userPinned = true;
    }

    function _isSpotifyWeb(p, metaOverride) {
        var target = p || root.activePlayer;
        if (!target) return false;
        var meta = metaOverride || _extractTrackMeta(target);
        var urlLower = String(meta.url || "").toLowerCase();
        var rawTitleLower = String(target.trackTitle || (target.metadata && target.metadata["xesam:title"]) || "").toLowerCase();
        return urlLower.indexOf("spotify") !== -1 || rawTitleLower.indexOf(" | spotify") !== -1;
    }

    function _isYouTubeWeb(p, metaOverride) {
        var target = p || root.activePlayer;
        if (!target) return false;
        var meta = metaOverride || _extractTrackMeta(target);
        var urlLower = String(meta.url || "").toLowerCase();
        if (urlLower.indexOf("youtube.com") !== -1 || urlLower.indexOf("youtu.be") !== -1) {
            return true;
        }
        return meta.ytId !== "" && meta.localPath === "";
    }

    function formatPlayerName(p) {
        var target = p || root.activePlayer;
        if (!target) return "No Player";
        var info = _detectPlayerInfo(target);
        var meta = _extractTrackMeta(target);
        if (_isSpotifyWeb(target, meta) || info.key === "spotify") return "Spotify";
        if (_isYouTubeWeb(target, meta)) {
            return String(meta.url || "").toLowerCase().indexOf("music.youtube.com") !== -1 ? "YT Music" : "YouTube";
        }
        return info.name;
    }

    function playerIconFor(p, forBarPill) {
        var target = p || root.activePlayer;
        if (!target) return "\uDB80\uDF86"; // 󰎆
        var isPl = (target.playbackState === MprisPlaybackState.Playing || target.isPlaying);
        if (forBarPill && !isPl) {
            return "\uf04c"; //  classic FontAwesome pause icon in bar pill
        }
        var info = _detectPlayerInfo(target);
        var meta = _extractTrackMeta(target);
        if (_isSpotifyWeb(target, meta) || info.key === "spotify") return "\uDB81\uDCC7"; // 󰓇 (nf-md-spotify U+F04C7)
        if (_isYouTubeWeb(target, meta)) return "\uDB81\uDDC3"; // 󰗃 (nf-md-youtube U+F05C3)
        return info.icon;
    }

    readonly property bool isPlaying: activePlayer
        ? (activePlayer.playbackState === MprisPlaybackState.Playing || activePlayer.isPlaying)
        : false

    readonly property bool isPaused: activePlayer
        ? (activePlayer.playbackState === MprisPlaybackState.Paused)
        : false

    readonly property string statusText: {
        if (!activePlayer) return "Inactive";
        if (isPlaying) return "Playing";
        if (isPaused) return "Paused";
        return "Stopped";
    }

    readonly property var _activeMeta: _extractTrackMeta(activePlayer)
    on_ActiveMetaChanged: {
        _ensureLocalArtwork();
        _scheduleArtResolve();
    }

    readonly property string title: _activeMeta.title || (activePlayer ? formatPlayerName(activePlayer) : "No media playing")
    readonly property string artist: _activeMeta.artist
    readonly property string displayArtist: {
        if (_activeMeta.artist) return _activeMeta.artist;
        if (!activePlayer) return "Launch an MPRIS player";
        var pName = formatPlayerName(activePlayer);
        if (_activeMeta.url.indexOf("file://") === 0) return "Local Media (" + pName + ")";
        return pName;
    }
    readonly property string album: {
        if (_activeMeta.album) return _activeMeta.album;
        var key = _albumArtKey(_activeMeta);
        var wm = key ? root.resolvedWebMeta[key] : null;
        return (wm && wm.album) ? String(wm.album) : "";
    }
    readonly property string pageUrl: _activeMeta.url
    readonly property string playerName: formatPlayerName(activePlayer)
    readonly property string playerIcon: playerIconFor(activePlayer, false)
    readonly property string barIcon: playerIconFor(activePlayer, true)

    readonly property string barText: {
        if (!activePlayer) return "";
        if (artist) return title + " \u2014 " + artist;
        return title;
    }

    readonly property string switcherLabel: {
        if (!activePlayer) return "\uDB80\uDF86 No Player";
        var base = playerIcon + " " + playerName;
        return playerCount > 1 ? (base + "  \u21C4") : base;
    }

    // ---------------- Asynchronous Local Artwork Extraction ----------------
    function reportArtError(failedUrl) {
        var u = String(failedUrl || "").trim();
        if (!u) return;
        var meta = root._activeMeta;
        if (!meta) return;
        if (meta.rawArtUrl && u === meta.rawArtUrl && !root.failedRawArtUrls[u]) {
            var nextFailed = Object.assign({}, root.failedRawArtUrls);
            nextFailed[u] = true;
            root.failedRawArtUrls = nextFailed;
            root._ensureLocalArtwork();
            root._scheduleArtResolve();
        }
    }

    function _ensureLocalArtwork() {
        var meta = root._activeMeta;
        if (!meta || !meta.localPath) return;
        if (meta.rawArtUrl !== "" && !root.failedRawArtUrls[meta.rawArtUrl]) return;
        var localPath = meta.localPath;
        if (root.resolvedLocalArt[localPath] || root.failedLocalArt[localPath]) return;

        var cachePath = _cacheFileForLocalPath(localPath);
        if (!cachePath) return;

        var rawUrl = meta.url || "";
        if (artExtractProc.running) {
            if (artExtractProc.srcPath !== localPath) {
                root.pendingArtSource = localPath;
                root.pendingArtRawUrl = rawUrl;
                root.pendingArtCache = cachePath;
            }
            return;
        }

        artExtractProc.srcPath = localPath;
        artExtractProc.rawUrl = rawUrl;
        artExtractProc.cachePath = cachePath;
        artExtractProc.running = true;
    }

    Process {
        id: artExtractProc
        property string srcPath: ""
        property string rawUrl: ""
        property string cachePath: ""
        command: [
            "python3",
            root.localThumbScript,
            artExtractProc.srcPath,
            artExtractProc.rawUrl,
            artExtractProc.cachePath
        ]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var out = String(text || "").trim();
                var sPath = artExtractProc.srcPath;
                var sep = out.indexOf("|");
                var kind = sep >= 0 ? out.slice(0, sep) : out;
                var val = sep >= 0 ? out.slice(sep + 1).trim() : "";
                if (kind === "OK" && sPath && val) {
                    root.resolvedLocalArt = root._pruneMap(root.resolvedLocalArt, sPath, val);
                } else if (sPath) {
                    root.failedLocalArt = root._pruneMap(root.failedLocalArt, sPath, true);
                }
            }
        }
        onExited: {
            if (root.pendingArtSource !== "" && root.pendingArtCache !== "") {
                var nextSrc = root.pendingArtSource;
                var nextRaw = root.pendingArtRawUrl;
                var nextCache = root.pendingArtCache;
                root.pendingArtSource = "";
                root.pendingArtRawUrl = "";
                root.pendingArtCache = "";
                artExtractProc.srcPath = nextSrc;
                artExtractProc.rawUrl = nextRaw;
                artExtractProc.cachePath = nextCache;
                artExtractProc.running = true;
            }
        }
    }

    function _albumArtKey(meta) {
        if (!meta || !meta.artist) return "";
        var unit = meta.album || meta.title || "";
        if (!unit) return "";
        return (meta.artist + "|" + unit).toLowerCase().trim();
    }

    function _scheduleArtResolve() {
        artCheckTimer.restart();
    }

    function _runWebArtResolver() {
        var meta = root._activeMeta;
        if (!meta || !meta.artist) return;

        var albumKey = _albumArtKey(meta);
        if (!albumKey) return;

        var raw = String(meta.rawArtUrl || "");
        var pbiPath = "";
        if (raw.indexOf("file:///tmp/plasma-browser-integration_artwork_") === 0) {
            pbiPath = raw.slice(7);
        }

        var rawBroken = (raw === "" || Boolean(root.failedRawArtUrls[raw]));
        var needsArt = !meta.localPath && !meta.ytId && !root.resolvedWebArt[albumKey] && (pbiPath !== "" || rawBroken);
        var rawLen = _playerMprisLength(root.activePlayer);
        var sibLen = _siblingValidLength(root.activePlayer, meta);
        var effectiveRawLen = sibLen > 0 ? sibLen : rawLen;
        var hasMeta = Boolean(root.resolvedWebMeta[albumKey]);
        var needsMeta = !meta.localPath && !hasMeta && (meta.album === "" || effectiveRawLen <= 31);

        if (!needsArt && !needsMeta) return;
        var failedTs = Number(root.failedWebArt[albumKey] || 0);
        if (failedTs > 0 && (Date.now() - failedTs) < root._failedWebTtlMs) return;

        var cachePath = _cacheFileForLocalPath("webart|" + albumKey);
        if (!cachePath) return;

        var sameAlbum = (albumKey === root._lastAlbumKey) ? "1" : "0";
        var posSec = String(Math.max(0, Math.round(Number(root.displayPosition || (root.activePlayer && root.activePlayer.position) || 0))));
        var req = {
            albumKey: albumKey,
            artist: meta.artist,
            album: meta.album || "",
            title: meta.title || "",
            cachePath: cachePath,
            pbiPath: pbiPath,
            prevSha1: root._lastValidPbiSha1,
            sameAlbum: sameAlbum,
            posSec: posSec,
            needMeta: needsMeta ? "1" : "0"
        };

        if (webArtProc.running) {
            root._pendingWebReq = req;
            return;
        }
        _startWebArtProc(req);
    }

    function _startWebArtProc(req) {
        webArtProc.reqAlbumKey = req.albumKey;
        webArtProc.command = [
            "python3",
            root.albumArtScript,
            req.artist,
            req.album,
            req.title,
            req.cachePath,
            req.pbiPath,
            req.prevSha1,
            req.sameAlbum,
            req.posSec,
            req.needMeta || "0"
        ];
        webArtProc.running = true;
    }

    Timer {
        id: artCheckTimer
        interval: 350
        repeat: false
        onTriggered: root._runWebArtResolver()
    }

    Process {
        id: webArtProc
        property string reqAlbumKey: ""
        command: ["true"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var lines = String(text || "").trim().split(/\r?\n/);
                var key = webArtProc.reqAlbumKey;
                var artLine = lines[0] || "";
                var sep = artLine.indexOf("|");
                var kind = sep >= 0 ? artLine.slice(0, sep) : artLine;
                var val = sep >= 0 ? artLine.slice(sep + 1).trim() : "";

                var parsedMeta = null;
                for (var i = 1; i < lines.length; i++) {
                    if (lines[i].indexOf("META|") === 0) {
                        try {
                            parsedMeta = JSON.parse(lines[i].slice(5));
                        } catch (e) {
                            parsedMeta = null;
                        }
                        break;
                    }
                }
                if (parsedMeta && key) {
                    root.resolvedWebMeta = root._pruneMap(root.resolvedWebMeta, key, parsedMeta);
                }

                if (kind === "FRESH" && key) {
                    if (val) root._lastValidPbiSha1 = val;
                    root._lastAlbumKey = key;
                    if (root.staleRawArtKeys[key]) {
                        var cleanStale = Object.assign({}, root.staleRawArtKeys);
                        delete cleanStale[key];
                        root.staleRawArtKeys = cleanStale;
                    }
                    root.artRevision++;
                } else if (kind === "WEB" && key && val) {
                    root.staleRawArtKeys = root._pruneMap(root.staleRawArtKeys, key, true);
                    root.resolvedWebArt = root._pruneMap(root.resolvedWebArt, key, root._encodeFileUrl(val));
                    root.artRevision++;
                } else if (key && !parsedMeta) {
                    root.failedWebArt = root._pruneMap(root.failedWebArt, key, Date.now());
                }
            }
        }
        onExited: {
            if (root._pendingWebReq) {
                var nxt = root._pendingWebReq;
                root._pendingWebReq = null;
                root._startWebArtProc(nxt);
            }
        }
    }

    // Resolve artwork URL:
    // Step A: resolved local artwork (Dolphin/freedesktop thumbnail or extracted art)
    // Step B: fetched web cover art (when PBI artwork is stale or absent)
    // Step C: direct player.trackArtUrl if non-empty, not failed, & not confirmed stale
    // Step D: YouTube ID fallback (from URL or yt-dlp [11-char-id] filename/title)
    readonly property string artUrl: {
        var meta = _activeMeta;
        var albumKey = _albumArtKey(meta);
        var rawOk = meta.rawArtUrl !== ""
            && !root.failedRawArtUrls[meta.rawArtUrl]
            && !(albumKey && root.staleRawArtKeys[albumKey]);
        if (meta.localPath && root.resolvedLocalArt[meta.localPath]) {
            return root.resolvedLocalArt[meta.localPath];
        }
        if (albumKey && root.resolvedWebArt[albumKey]) {
            return root.resolvedWebArt[albumKey];
        }
        if (rawOk) {
            return meta.rawArtUrl;
        }
        if (meta.ytId) {
            return "https://i.ytimg.com/vi/" + meta.ytId + "/hqdefault.jpg";
        }
        return "";
    }

    function _playerMprisLength(pl) {
        if (!pl) return 0;
        var meta = pl.metadata || {};
        var rawMicro = Number(meta["mpris:length"] || 0);
        if (rawMicro > 0 && isFinite(rawMicro)) return rawMicro / 1000000.0;
        var len = Number(pl.length || 0);
        if (len > 0 && isFinite(len)) return len;
        return 0;
    }

    function _siblingBrowserPlayer(p) {
        if (!p) return null;
        var info = _detectPlayerInfo(p);
        if (!info.isPbi || !info.isBrowser || info.key === "browser") return null;
        var list = root.rawPlayers || [];
        var pUrl = String((p.metadata && p.metadata["xesam:url"]) || "");
        var best = null;
        for (var i = 0; i < list.length; i++) {
            var cand = list[i];
            if (cand === p) continue;
            var cInfo = _detectPlayerInfo(cand);
            if (!cInfo.isPbi && cInfo.isBrowser && cInfo.key === info.key) {
                var cUrl = String((cand.metadata && cand.metadata["xesam:url"]) || "");
                if (pUrl && cUrl && pUrl === cUrl) return cand;
                if (!best) best = cand;
            }
        }
        return best;
    }

    function _siblingValidLength(p, activeMeta) {
        var sib = _siblingBrowserPlayer(p);
        if (!sib) return 0;
        var sibLen = _playerMprisLength(sib);
        if (sibLen <= 31) return 0;
        var sibMeta = _extractTrackMeta(sib);
        var aTitle = String((activeMeta && activeMeta.title) || "").toLowerCase().trim();
        var sTitle = String((sibMeta && sibMeta.title) || "").toLowerCase().trim();
        if (aTitle && sTitle && aTitle === sTitle) {
            return sibLen;
        }
        return 0;
    }

    readonly property real length: {
        if (!activePlayer) return 0;
        var rawLen = _playerMprisLength(activePlayer);
        var meta = _activeMeta;
        if (rawLen <= 31) {
            var sibLen = _siblingValidLength(activePlayer, meta);
            if (sibLen > 0) return sibLen;
            var key = _albumArtKey(meta);
            var wm = key ? root.resolvedWebMeta[key] : null;
            var webDur = (wm && wm.duration) ? Number(wm.duration) : 0;
            if (webDur > 31 || (rawLen <= 0 && webDur > 0)) {
                return webDur;
            }
        }
        return rawLen;
    }

    readonly property bool canSeek: activePlayer ? Boolean(activePlayer.canSeek || length > 0) : false
    readonly property real position: displayPosition

    function formatTime(seconds) {
        if (seconds === undefined || seconds === null || isNaN(seconds) || seconds < 0) {
            return "--:--";
        }
        var total = Math.floor(seconds);
        var hours = Math.floor(total / 3600);
        var minutes = Math.floor((total % 3600) / 60);
        var secs = total % 60;
        var mm = String(minutes).padStart(2, "0");
        var ss = String(secs).padStart(2, "0");
        if (hours > 0) {
            return hours + ":" + mm + ":" + ss;
        }
        return mm + ":" + ss;
    }

    function _syncPositionFromPlayer(force) {
        if (!root.activePlayer) {
            root.displayPosition = 0;
            return;
        }
        var now = Date.now();
        if (!force && now < root._seekingLockoutUntil) {
            if (root.isPlaying && root._lastTickMs > 0) {
                var dt = (now - root._lastTickMs) / 1000.0;
                if (dt > 0 && dt < 2.5) {
                    root._lockedPosition += dt;
                    if (root.length > 0) {
                        root._lockedPosition = Math.min(root._lockedPosition, root.length);
                    }
                    root.displayPosition = root._lockedPosition;
                }
            }
            root._lastTickMs = now;
            return;
        }
        root._lastTickMs = now;
        var rawPos = Number(root.activePlayer.position || 0);
        if (!isFinite(rawPos) || rawPos < 0) rawPos = 0;
        if (root.length > 0) {
            rawPos = Math.min(rawPos, root.length);
        }
        root.displayPosition = rawPos;
    }

    function seekTo(seconds) {
        if (!root.activePlayer || !root.canSeek) return;
        var target = Math.max(0, Number(seconds || 0));
        if (root.length > 0) {
            target = Math.min(target, root.length);
        }
        var now = Date.now();
        root._seekingLockoutUntil = now + 1200;
        root._lockedPosition = target;
        root._lastTickMs = now;
        root.displayPosition = target;
        root.activePlayer.position = target;
    }

    function togglePlaying() {
        if (!root.activePlayer) return;
        root.activePlayer.togglePlaying();
    }

    function next() {
        if (!root.activePlayer) return;
        if (root.activePlayer.canGoNext) {
            root.activePlayer.next();
            return;
        }
        var sib = _siblingBrowserPlayer(root.activePlayer);
        if (sib && sib.canGoNext) {
            sib.next();
        }
    }

    function previous() {
        if (!root.activePlayer) return;
        if (root.activePlayer.canGoPrevious) {
            root.activePlayer.previous();
            return;
        }
        var sib = _siblingBrowserPlayer(root.activePlayer);
        if (sib && sib.canGoPrevious) {
            sib.previous();
        }
    }

    function stepVolume(delta) {
        var step = delta > 0 ? 0.05 : -0.05;
        if (root.activePlayer && root.activePlayer.volumeSupported) {
            var nextVol = Math.max(0.0, Math.min(1.0, Number(root.activePlayer.volume || 0) + step));
            root.activePlayer.volume = nextVol;
        } else {
            Audio.stepVolume(delta);
        }
    }

    // Poll position smoothly only while the active player is playing
    Timer {
        interval: 500
        running: Boolean(root.activePlayer && (root.activePlayer.playbackState === MprisPlaybackState.Playing || root.activePlayer.isPlaying))
        repeat: true
        onTriggered: {
            root._checkAutoSwitch();
            root._ensureLocalArtwork();
            if (root.activePlayer && root.activePlayer.positionSupported) {
                root.activePlayer.positionChanged();
            }
            root._syncPositionFromPlayer(false);
        }
    }

    Connections {
        target: root.activePlayer
        function onPostTrackChanged() {
            root._seekingLockoutUntil = 0;
            root._syncPositionFromPlayer(true);
            root._ensureLocalArtwork();
        }
        function onPlaybackStateChanged() {
            root._checkAutoSwitch();
            root._syncPositionFromPlayer(false);
        }
    }
}
