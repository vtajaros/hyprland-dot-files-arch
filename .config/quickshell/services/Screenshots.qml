pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Manages recent screenshot captures, rolling cache persistence (~/.cache/quickshell/screenshots),
// Android-style corner preview chip timing, and drawer actions (Copy, Annotate, Save, Delete).
Singleton {
    id: root

    readonly property string cacheDir: Quickshell.env("HOME") + "/.cache/quickshell/screenshots"
    readonly property string savedDir: Quickshell.env("HOME") + "/Pictures/Screenshots"
    readonly property string indexPath: cacheDir + "/index.json"
    readonly property int maxItems: 20

    property var items: []
    property var latestItem: null
    property int captureSeq: 0
    property bool chipVisible: false
    property bool chipHovered: false
    property bool drawerOpen: false
    property string statusBanner: ""

    property bool _saveQueued: false

    Timer {
        id: chipHideTimer
        interval: 2600
        running: root.chipVisible && !root.chipHovered && !root.drawerOpen
        repeat: false
        onTriggered: root.chipVisible = false
    }

    Timer {
        id: statusClearTimer
        interval: 1800
        repeat: false
        onTriggered: root.statusBanner = ""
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

    function _persistIndex() {
        saveIndexProc.payload = JSON.stringify(root.items);
        if (saveIndexProc.running) {
            root._saveQueued = true;
        } else {
            saveIndexProc.running = true;
        }
    }

    function _deleteCacheFile(filePath) {
        var p = String(filePath || "");
        if (p !== "" && p.indexOf(root.cacheDir + "/") === 0) {
            Quickshell.execDetached(["rm", "-f", p]);
        }
    }

    function capture(path, mode, savedPath) {
        var p = String(path || "").trim();
        if (p === "") {
            return JSON.stringify({ ok: false, error: "empty path" });
        }

        var entry = {
            id: String(Date.now()) + "-" + String(Math.floor(Math.random() * 10000)),
            path: p,
            savedPath: String(savedPath || "").trim(),
            mode: String(mode || "screenshot").trim(),
            timestamp: Qt.formatDateTime(new Date(), "hh:mm:ss AP")
        };

        var next = [entry];
        for (var i = 0; i < root.items.length; i++) {
            if (root.items[i] && root.items[i].path !== p) {
                next.push(root.items[i]);
            }
        }

        while (next.length > root.maxItems) {
            var evicted = next.pop();
            if (evicted) root._deleteCacheFile(evicted.path);
        }

        root.items = next;
        root.latestItem = entry;
        root.captureSeq += 1;
        root.statusBanner = "";
        if (!root.drawerOpen) {
            root.chipVisible = true;
            chipHideTimer.restart();
        }
        root._persistIndex();

        return JSON.stringify({
            ok: true,
            count: root.items.length,
            latest: entry
        });
    }

    function toggleDrawer() {
        if (root.drawerOpen) closeDrawer();
        else openDrawer();
    }

    function openDrawer() {
        Popups.closeAll();
        root.chipVisible = false;
        root.drawerOpen = true;
    }

    function closeDrawer() {
        root.drawerOpen = false;
    }

    function dismissChip() {
        root.chipVisible = false;
    }

    function copyItem(item) {
        if (!item || !item.path) return;
        Quickshell.execDetached([
            "bash", "-c",
            "wl-copy -t image/png < \"$1\" >/dev/null 2>&1",
            "_", item.path
        ]);
        root.statusBanner = "Copied to clipboard";
        statusClearTimer.restart();
    }

    function annotateItem(item) {
        if (!item || !item.path) return;
        root.drawerOpen = false;
        root.chipVisible = false;
        Quickshell.execDetached([
            "/home/delata/.local/bin/spectacle-hypr",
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
        if (saveFileProc.running) return;
        saveFileProc.targetId = item.id;
        saveFileProc.sourcePath = item.path;
        saveFileProc.running = true;
    }

    function openFolder() {
        root.drawerOpen = false;
        root.chipVisible = false;
        Quickshell.execDetached([
            "bash", "-c",
            "mkdir -p \"$1\" && exec dolphin \"$1\"",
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
        root._deleteCacheFile(item.path);
        root.items = next;

        if (root.latestItem && root.latestItem.id === item.id) {
            root.chipVisible = false;
            root.latestItem = next.length > 0 ? next[0] : null;
        }
        root._persistIndex();
    }

    function clearAll() {
        var toDelete = [];
        for (var i = 0; i < root.items.length; i++) {
            var p = root.items[i] ? String(root.items[i].path || "") : "";
            if (p !== "" && p.indexOf(root.cacheDir + "/") === 0) {
                toDelete.push(p);
            }
        }
        if (toDelete.length > 0) {
            Quickshell.execDetached(["rm", "-f"].concat(toDelete));
        }
        root.items = [];
        root.latestItem = null;
        root.chipVisible = false;
        root._persistIndex();
    }

    function statusJson() {
        return JSON.stringify({
            count: root.items.length,
            chipVisible: root.chipVisible,
            drawerOpen: root.drawerOpen,
            latest: root.latestItem,
            cacheDir: root.cacheDir
        });
    }

    Process {
        id: loadIndexProc
        command: [
            "python3", "-c",
            "import json, os, sys\n" +
            "p = sys.argv[1]\n" +
            "if not os.path.isfile(p):\n" +
            "    print('[]'); sys.exit(0)\n" +
            "try:\n" +
            "    data = json.load(open(p, 'r', encoding='utf-8'))\n" +
            "    out = [x for x in data if isinstance(x, dict) and os.path.isfile(x.get('path', ''))]\n" +
            "    print(json.dumps(out[:int(sys.argv[2])]))\n" +
            "except Exception:\n" +
            "    print('[]')\n",
            root.indexPath,
            String(root.maxItems)
        ]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                try {
                    var parsed = JSON.parse(String(text || "[]").trim() || "[]");
                    if (Array.isArray(parsed)) {
                        root.items = parsed;
                        root.latestItem = parsed.length > 0 ? parsed[0] : null;
                    }
                } catch (e) {
                    root.items = [];
                    root.latestItem = null;
                }
            }
        }
    }

    Process {
        id: saveIndexProc
        property string payload: "[]"
        command: [
            "python3", "-c",
            "import os, sys\n" +
            "p = sys.argv[1]\n" +
            "os.makedirs(os.path.dirname(p), exist_ok=True)\n" +
            "tmp = p + '.tmp'\n" +
            "with open(tmp, 'w', encoding='utf-8') as f:\n" +
            "    f.write(sys.argv[2])\n" +
            "os.replace(tmp, p)\n",
            root.indexPath,
            saveIndexProc.payload
        ]
        onExited: {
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
        command: [
            "bash", "-c",
            "src=\"$1\"; dir=\"$2\"\n" +
            "[ -f \"$src\" ] || exit 1\n" +
            "mkdir -p \"$dir\"\n" +
            "base=\"Screenshot_$(date +%Y%m%d_%H%M%S)\"\n" +
            "dest=\"$dir/${base}.png\"\n" +
            "n=1\n" +
            "while [ -e \"$dest\" ]; do\n" +
            "  dest=\"$dir/${base}_${n}.png\"\n" +
            "  n=$((n + 1))\n" +
            "done\n" +
            "cp -f \"$src\" \"$dest\" && printf '%s' \"$dest\"\n",
            "_",
            saveFileProc.sourcePath,
            root.savedDir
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
                        var copy = Object.assign({}, it, { savedPath: dest });
                        updated.push(copy);
                        if (root.latestItem && root.latestItem.id === copy.id) {
                            root.latestItem = copy;
                        }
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
    }

    Component.onCompleted: loadIndexProc.running = true
}
