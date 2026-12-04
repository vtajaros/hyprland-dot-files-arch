pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../theme"

// Persistent Wayland clipboard manager (text, images, and screenshots).
// Watches wl-paste changes via clipboard-capture.py and stores up to ShellConfig.clipboardMaxItems items.
Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || (Quickshell.env("USER") ? ("/home/" + Quickshell.env("USER")) : "")
    readonly property string cacheDir: homeDir + "/.cache/quickshell/clipboard"
    readonly property string imagesDir: cacheDir + "/images"
    readonly property string indexPath: cacheDir + "/index.json"
    readonly property string screenshotsCacheDir: homeDir + "/.cache/quickshell/screenshots"
    readonly property string legacyScreenshotsIndex: screenshotsCacheDir + "/index.json"
    readonly property string savedDir: homeDir + "/Pictures/Screenshots"
    readonly property string captureScript: homeDir + "/.config/quickshell/scripts/clipboard-capture.py"
    readonly property int maxItems: ShellConfig.clipboardMaxItems

    property var items: []
    property bool drawerOpen: false
    property string activeTab: "all" // "all" | "text" | "image" | "screenshot"
    property string statusBanner: ""

    property string _ignoreNextHash: ""
    property bool _indexLoaded: false
    property bool _captureQueued: false
    property bool _saveQueued: false
    property var _hashQueue: []
    property var _saveFileQueue: []
    property string _copyTextQueued: ""
    property int _watcherBackoffMs: 500

    Timer {
        id: ignoreHashTimer
        interval: 1200
        repeat: false
        onTriggered: root._ignoreNextHash = ""
    }

    Timer {
        id: statusClearTimer
        interval: 1800
        repeat: false
        onTriggered: root.statusBanner = ""
    }

    Timer {
        id: captureDebounce
        interval: 80
        repeat: false
        onTriggered: {
            if (captureProc.running) {
                root._captureQueued = true;
            } else {
                captureProc.running = true;
            }
        }
    }

    function itemsForTab(tab) {
        if (!tab || tab === "all") return root.items;
        var out = [];
        for (var i = 0; i < root.items.length; i++) {
            var it = root.items[i];
            if (it && it.kind === tab) out.push(it);
        }
        return out;
    }

    function countForTab(tab) {
        if (!tab || tab === "all") return root.items.length;
        var n = 0;
        for (var i = 0; i < root.items.length; i++) {
            if (root.items[i] && root.items[i].kind === tab) n++;
        }
        return n;
    }

    function modeLabel(mode) {
        switch (String(mode || "")) {
        case "fullscreen": return "Fullscreen";
        case "region": return "Region";
        case "window": return "Window";
        case "monitor": return "Monitor";
        default: return "Capture";
        }
    }

    function _makeId() {
        return String(Date.now()) + "-" + String(Math.floor(Math.random() * 100000));
    }

    function _nowTimestamp() {
        return Qt.formatDateTime(new Date(), "hh:mm:ss AP");
    }

    function _isManagedCacheFile(filePath) {
        var p = String(filePath || "");
        if (p === "" || p.indexOf("\0") !== -1) return false;
        if (/(?:^|\/)\.\.(?:\/|$)/.test(p)) return false;
        return p.indexOf(root.imagesDir + "/") === 0 || p.indexOf(root.screenshotsCacheDir + "/") === 0;
    }

    function _isPathReferenced(filePath, list) {
        var p = String(filePath || "");
        if (p === "") return false;
        for (var i = 0; i < list.length; i++) {
            if (list[i] && list[i].path === p) return true;
        }
        return false;
    }

    function _deleteManagedIfUnused(filePath, remainingList) {
        if (_isManagedCacheFile(filePath) && !_isPathReferenced(filePath, remainingList)) {
            Quickshell.execDetached(["rm", "-f", "--", filePath]);
        }
    }

    function _persistIndex() {
        if (!root._indexLoaded) {
            root._saveQueued = true;
            return;
        }
        saveIndexProc.payload = JSON.stringify(root.items);
        if (saveIndexProc.running) {
            root._saveQueued = true;
        } else {
            saveIndexProc.running = true;
        }
    }

    function _trimAndCleanup(list) {
        var next = list.slice(0);
        var evictedPaths = [];
        while (next.length > root.maxItems) {
            var evicted = next.pop();
            if (evicted && evicted.path) evictedPaths.push(evicted.path);
        }
        for (var i = 0; i < evictedPaths.length; i++) {
            _deleteManagedIfUnused(evictedPaths[i], next);
        }
        return next;
    }

    function toggleDrawer() {
        if (root.drawerOpen) closeDrawer();
        else openDrawer();
    }

    function openDrawer() {
        Popups.closeAll();
        Notifications.closeDrawer();
        root.drawerOpen = true;
    }

    function closeDrawer() {
        root.drawerOpen = false;
    }

    function copyItem(item, closeAfter) {
        if (!item) return;

        root._ignoreNextHash = String(item.hash || "");
        if (root._ignoreNextHash !== "") {
            ignoreHashTimer.restart();
        }

        if (item.kind === "text") {
            var txt = String(item.text || "");
            if (copyTextProc.running) {
                root._copyTextQueued = txt;
            } else {
                copyTextProc.pendingText = txt;
                copyTextProc.running = true;
            }
        } else if (item.path) {
            Quickshell.execDetached([
                "bash", "-c",
                "wl-copy -t \"$2\" < \"$1\" >/dev/null 2>&1",
                "_", String(item.path), String(item.mime || "image/png")
            ]);
        } else {
            return;
        }

        // Move copied item to the top of history
        var next = [item];
        for (var i = 0; i < root.items.length; i++) {
            var it = root.items[i];
            if (it && it.id !== item.id) next.push(it);
        }
        root.items = next;
        root._persistIndex();

        if (closeAfter !== false) {
            root.closeDrawer();
        } else {
            root.statusBanner = "Copied to clipboard";
            statusClearTimer.restart();
        }
    }

    function annotateItem(item) {
        if (!item || !item.path) return;
        root.closeDrawer();
        Quickshell.execDetached([
            root.homeDir + "/.local/bin/spectacle-hypr",
            "--edit-existing",
            item.path
        ]);
    }

    function saveItem(item) {
        if (!item || !item.path) return;
        if (item.savedPath && item.savedPath !== "") {
            root.statusBanner = "Already saved";
            statusClearTimer.restart();
            return;
        }
        var job = {
            id: item.id,
            path: item.path,
            prefix: (item.kind === "screenshot") ? "Screenshot" : "Clipboard"
        };
        if (saveFileProc.running) {
            for (var i = 0; i < root._saveFileQueue.length; i++) {
                if (root._saveFileQueue[i].id === job.id) return;
            }
            root._saveFileQueue.push(job);
            return;
        }
        saveFileProc.targetId = job.id;
        saveFileProc.sourcePath = job.path;
        saveFileProc.filePrefix = job.prefix;
        saveFileProc.running = true;
    }

    function openFolder() {
        root.closeDrawer();
        Quickshell.execDetached([
            "bash", "-c",
            "mkdir -p \"$1\" && exec xdg-open \"$1\"",
            "_", root.savedDir
        ]);
    }

    function deleteItem(item) {
        if (!item) return;
        var next = [];
        for (var i = 0; i < root.items.length; i++) {
            if (root.items[i] && root.items[i].id !== item.id) {
                next.push(root.items[i]);
            }
        }
        root.items = next;
        if (item.path) {
            _deleteManagedIfUnused(item.path, next);
        }
        root._persistIndex();
    }

    function clearTab(tab) {
        var target = tab || root.activeTab || "all";
        var kept = [];
        var removedPaths = [];

        for (var i = 0; i < root.items.length; i++) {
            var it = root.items[i];
            if (!it) continue;
            if (target === "all" || it.kind === target) {
                if (it.path) removedPaths.push(it.path);
            } else {
                kept.push(it);
            }
        }

        root.items = kept;
        for (var j = 0; j < removedPaths.length; j++) {
            _deleteManagedIfUnused(removedPaths[j], kept);
        }
        root._persistIndex();
    }

    function ingestWatcherEntry(obj) {
        if (!obj || !obj.kind || !obj.hash) return;

        if (root._ignoreNextHash !== "" && obj.hash === root._ignoreNextHash) {
            root._ignoreNextHash = "";
            ignoreHashTimer.stop();
            return;
        }

        var existingShot = null;
        var oldDupPaths = [];
        var filtered = [];

        for (var i = 0; i < root.items.length; i++) {
            var it = root.items[i];
            if (!it) continue;
            if (it.hash && it.hash === obj.hash) {
                if (it.kind === "screenshot" && obj.kind === "image" && !existingShot) {
                    existingShot = it;
                } else if (it.path && it.path !== obj.path) {
                    oldDupPaths.push(it.path);
                }
            } else {
                filtered.push(it);
            }
        }

        // Preserve existing screenshot metadata instead of downgrading to plain image
        if (existingShot) {
            var next = [existingShot].concat(filtered);
            root.items = _trimAndCleanup(next);
            if (obj.path && obj.path !== existingShot.path) {
                _deleteManagedIfUnused(obj.path, root.items);
            }
            root._persistIndex();
            return;
        }

        var entry;
        if (obj.kind === "text") {
            entry = {
                id: _makeId(),
                kind: "text",
                hash: String(obj.hash),
                text: String(obj.text || ""),
                preview: String(obj.preview || ""),
                lineCount: Number(obj.lineCount || 1),
                charCount: Number(obj.charCount || 0),
                timestamp: _nowTimestamp()
            };
        } else if (obj.kind === "image") {
            entry = {
                id: _makeId(),
                kind: "image",
                hash: String(obj.hash),
                path: String(obj.path || ""),
                mime: String(obj.mime || "image/png"),
                width: Number(obj.width || 0),
                height: Number(obj.height || 0),
                savedPath: "",
                timestamp: _nowTimestamp()
            };
        } else {
            return;
        }

        var updated = _trimAndCleanup([entry].concat(filtered));
        root.items = updated;
        for (var k = 0; k < oldDupPaths.length; k++) {
            _deleteManagedIfUnused(oldDupPaths[k], updated);
        }
        root._persistIndex();
    }

    function ingestScreenshot(path, mode, savedPath, idHint) {
        var p = String(path || "").trim();
        if (p === "") return;

        var entry = {
            id: idHint ? String(idHint) : _makeId(),
            kind: "screenshot",
            hash: "",
            path: p,
            savedPath: String(savedPath || "").trim(),
            mode: String(mode || "screenshot").trim(),
            mime: "image/png",
            width: 0,
            height: 0,
            timestamp: _nowTimestamp()
        };

        var filtered = [];
        for (var i = 0; i < root.items.length; i++) {
            var it = root.items[i];
            if (it && it.path !== p) filtered.push(it);
        }

        root.items = _trimAndCleanup([entry].concat(filtered));
        root._persistIndex();

        root._hashQueue.push({ id: entry.id, path: p });
        _pumpHashQueue();
    }

    function _pumpHashQueue() {
        if (hashFileProc.running || root._hashQueue.length === 0) return;
        var job = root._hashQueue.shift();
        hashFileProc._streamDone = false;
        hashFileProc._exitedDone = false;
        hashFileProc.targetId = job.id;
        hashFileProc.targetPath = job.path;
        hashFileProc.running = true;
    }

    function _applyScreenshotHash(targetId, info) {
        if (!info || !info.hash) return;
        var hashStr = String(info.hash);
        var w = Number(info.width || 0);
        var h = Number(info.height || 0);

        var targetEntry = null;
        for (var i = 0; i < root.items.length; i++) {
            if (root.items[i] && root.items[i].id === targetId) {
                targetEntry = root.items[i];
                break;
            }
        }
        if (!targetEntry) return;

        var enriched = Object.assign({}, targetEntry, {
            hash: hashStr,
            width: w,
            height: h
        });

        var next = [];
        var removedPaths = [];
        for (var j = 0; j < root.items.length; j++) {
            var it = root.items[j];
            if (!it) continue;
            if (it.id === targetId) {
                next.push(enriched);
            } else if (it.hash && it.hash === hashStr) {
                if (it.path && it.path !== enriched.path) removedPaths.push(it.path);
            } else {
                next.push(it);
            }
        }

        root.items = next;
        for (var k = 0; k < removedPaths.length; k++) {
            _deleteManagedIfUnused(removedPaths[k], next);
        }
        root._persistIndex();
    }

    function statusJson() {
        return JSON.stringify({
            count: root.items.length,
            drawerOpen: root.drawerOpen,
            activeTab: root.activeTab,
            cacheDir: root.cacheDir
        });
    }

    // Persistent clipboard monitor
    Timer {
        id: watcherRestartTimer
        interval: root._watcherBackoffMs
        repeat: false
        onTriggered: {
            if (root._indexLoaded && !watcherProc.running) {
                watcherProc.running = true;
            }
        }
    }

    Process {
        id: watcherProc
        running: root._indexLoaded
        command: ["wl-paste", "--watch", "echo", "changed"]
        stdout: SplitParser {
            onRead: function() {
                root._watcherBackoffMs = 500;
                captureDebounce.restart();
            }
        }
        onExited: {
            if (root._indexLoaded) {
                watcherRestartTimer.restart();
                root._watcherBackoffMs = Math.min(10000, root._watcherBackoffMs * 2);
            }
        }
    }

    Process {
        id: copyTextProc
        property string pendingText: ""
        stdinEnabled: true
        command: ["wl-copy", "-t", "text/plain"]
        onStarted: {
            copyTextProc.write(copyTextProc.pendingText);
            copyTextProc.pendingText = "";
            copyTextProc.stdinEnabled = false;
        }
        onExited: {
            copyTextProc.stdinEnabled = true;
            if (root._copyTextQueued !== "") {
                copyTextProc.pendingText = root._copyTextQueued;
                root._copyTextQueued = "";
                copyTextProc.running = true;
            }
        }
    }

    Process {
        id: captureProc
        command: ["python3", root.captureScript]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var raw = String(text || "").trim();
                if (raw !== "") {
                    try {
                        var parsed = JSON.parse(raw);
                        root.ingestWatcherEntry(parsed);
                    } catch (e) {}
                }
            }
        }
        onExited: {
            if (root._captureQueued) {
                root._captureQueued = false;
                captureProc.running = true;
            }
        }
    }

    Process {
        id: hashFileProc
        property string targetId: ""
        property string targetPath: ""
        property bool _streamDone: false
        property bool _exitedDone: false
        command: ["python3", root.captureScript, "--hash-file", hashFileProc.targetPath]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var raw = String(text || "").trim();
                if (raw !== "") {
                    try {
                        var parsed = JSON.parse(raw);
                        root._applyScreenshotHash(hashFileProc.targetId, parsed);
                    } catch (e) {}
                }
                hashFileProc._streamDone = true;
                if (hashFileProc._exitedDone) root._pumpHashQueue();
            }
        }
        onExited: {
            hashFileProc._exitedDone = true;
            if (hashFileProc._streamDone) root._pumpHashQueue();
        }
    }

    Process {
        id: loadIndexProc
        command: [
            "python3", "-c",
            "import json, os, sys\n" +
            "idx_path, legacy_path, max_n = sys.argv[1], sys.argv[2], int(sys.argv[3])\n" +
            "if os.path.isfile(idx_path):\n" +
            "    try:\n" +
            "        data = json.load(open(idx_path, 'r', encoding='utf-8'))\n" +
            "        out = []\n" +
            "        for x in data:\n" +
            "            if not isinstance(x, dict): continue\n" +
            "            k = x.get('kind', '')\n" +
            "            if k == 'text' and x.get('text'):\n" +
            "                out.append(x)\n" +
            "            elif k in ('image', 'screenshot') and os.path.isfile(x.get('path', '')):\n" +
            "                out.append(x)\n" +
            "        print(json.dumps(out[:max_n], ensure_ascii=False))\n" +
            "        sys.exit(0)\n" +
            "    except Exception:\n" +
            "        print('[]'); sys.exit(0)\n" +
            "if os.path.isfile(legacy_path):\n" +
            "    try:\n" +
            "        data = json.load(open(legacy_path, 'r', encoding='utf-8'))\n" +
            "        out = []\n" +
            "        for x in data:\n" +
            "            if isinstance(x, dict) and os.path.isfile(x.get('path', '')):\n" +
            "                item = dict(x)\n" +
            "                item.setdefault('kind', 'screenshot')\n" +
            "                item.setdefault('mime', 'image/png')\n" +
            "                item.setdefault('hash', '')\n" +
            "                item.setdefault('width', 0)\n" +
            "                item.setdefault('height', 0)\n" +
            "                out.append(item)\n" +
            "        print(json.dumps(out[:max_n], ensure_ascii=False))\n" +
            "        sys.exit(0)\n" +
            "    except Exception:\n" +
            "        pass\n" +
            "print('[]')\n",
            root.indexPath,
            root.legacyScreenshotsIndex,
            String(root.maxItems)
        ]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    var parsed = JSON.parse(String(text || "[]").trim() || "[]");
                    if (Array.isArray(parsed)) {
                        root.items = parsed;
                    }
                } catch (e) {
                    root.items = [];
                }
                root._indexLoaded = true;
                if (root._saveQueued) {
                    root._saveQueued = false;
                    root._persistIndex();
                }
            }
        }
        onExited: {
            if (!root._indexLoaded) {
                root._indexLoaded = true;
            }
        }
    }

    Process {
        id: saveIndexProc
        property string payload: "[]"
        stdinEnabled: true
        command: [
            "python3", "-c",
            "import os, sys\n" +
            "p = sys.argv[1]\n" +
            "data = sys.stdin.read()\n" +
            "os.makedirs(os.path.dirname(p), exist_ok=True)\n" +
            "tmp = p + '.' + str(os.getpid()) + '.tmp'\n" +
            "with open(tmp, 'w', encoding='utf-8') as f:\n" +
            "    f.write(data)\n" +
            "os.replace(tmp, p)\n",
            root.indexPath
        ]
        onStarted: {
            saveIndexProc.write(saveIndexProc.payload);
            saveIndexProc.stdinEnabled = false;
        }
        onExited: {
            saveIndexProc.stdinEnabled = true;
            if (root._saveQueued) {
                root._saveQueued = false;
                saveIndexProc.payload = JSON.stringify(root.items);
                saveIndexProc.running = true;
            }
        }
    }

    Process {
        id: saveFileProc
        property string targetId: ""
        property string sourcePath: ""
        property string filePrefix: "Screenshot"
        command: [
            "bash", "-c",
            "src=\"$1\"; dir=\"$2\"; prefix=\"$3\"\n" +
            "[ -f \"$src\" ] || exit 1\n" +
            "mkdir -p \"$dir\"\n" +
            "fname=\"${src##*/}\"\n" +
            "ext=\"${fname##*.}\"\n" +
            "[ -n \"$ext\" ] && [ \"$ext\" != \"$fname\" ] || ext=\"png\"\n" +
            "base=\"${prefix}_$(date +%Y%m%d_%H%M%S)\"\n" +
            "dest=\"$dir/${base}.${ext}\"\n" +
            "n=1\n" +
            "while [ -e \"$dest\" ]; do\n" +
            "  dest=\"$dir/${base}_${n}.${ext}\"\n" +
            "  n=$((n + 1))\n" +
            "done\n" +
            "cp -f \"$src\" \"$dest\" && printf '%s' \"$dest\"\n",
            "_",
            saveFileProc.sourcePath,
            root.savedDir,
            saveFileProc.filePrefix
        ]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var dest = String(text || "").trim();
                if (dest === "") return;

                var updated = [];
                for (var i = 0; i < root.items.length; i++) {
                    var it = root.items[i];
                    if (it && it.id === saveFileProc.targetId) {
                        updated.push(Object.assign({}, it, { savedPath: dest }));
                    } else {
                        updated.push(it);
                    }
                }
                root.items = updated;
                root.statusBanner = "Saved to Screenshots";
                statusClearTimer.restart();
                root._persistIndex();
            }
        }
        onExited: function(exitCode) {
            if (exitCode !== 0) {
                root.statusBanner = "Failed to save file";
                statusClearTimer.restart();
            }
            if (root._saveFileQueue.length > 0) {
                var nextJob = root._saveFileQueue.shift();
                saveFileProc.targetId = nextJob.id;
                saveFileProc.sourcePath = nextJob.path;
                saveFileProc.filePrefix = nextJob.prefix;
                saveFileProc.running = true;
            }
        }
    }

    Component.onCompleted: loadIndexProc.running = true
}
