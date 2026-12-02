pragma Singleton
import QtQuick
import Quickshell

// Bridges screenshot captures (flash overlay & Android-style corner preview chip)
// with the unified Clipboard service.
Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || (Quickshell.env("USER") ? ("/home/" + Quickshell.env("USER")) : "")
    readonly property string cacheDir: homeDir + "/.cache/quickshell/screenshots"
    readonly property string savedDir: homeDir + "/Pictures/Screenshots"
    readonly property int maxItems: Clipboard.maxItems

    readonly property var items: Clipboard.itemsForTab("screenshot")
    property var latestItem: null
    property int captureSeq: 0
    property bool chipVisible: false
    property bool chipHovered: false
    readonly property bool drawerOpen: Clipboard.drawerOpen
    readonly property string statusBanner: Clipboard.statusBanner

    function _syncChipTimer() {
        if (root.chipVisible && !root.chipHovered && !root.drawerOpen) {
            chipHideTimer.restart();
        } else {
            chipHideTimer.stop();
        }
    }

    onChipVisibleChanged: _syncChipTimer()
    onChipHoveredChanged: _syncChipTimer()
    onDrawerOpenChanged: _syncChipTimer()

    Timer {
        id: chipHideTimer
        interval: 2600
        repeat: false
        onTriggered: root.chipVisible = false
    }

    Connections {
        target: Clipboard
        function onItemsChanged() {
            var shots = Clipboard.itemsForTab("screenshot");
            if (!root.latestItem) {
                root.latestItem = shots.length > 0 ? shots[0] : null;
                return;
            }
            var found = null;
            for (var i = 0; i < shots.length; i++) {
                if (shots[i] && shots[i].id === root.latestItem.id) {
                    found = shots[i];
                    break;
                }
            }
            if (found) {
                root.latestItem = found;
            } else {
                root.chipVisible = false;
                root.latestItem = shots.length > 0 ? shots[0] : null;
            }
        }
    }

    function modeLabel(mode) {
        return Clipboard.modeLabel(mode);
    }

    function capture(path, mode, savedPath) {
        var p = String(path || "").trim();
        if (p === "") {
            return JSON.stringify({ ok: false, error: "empty path" });
        }

        var entryId = String(Date.now()) + "-" + String(Math.floor(Math.random() * 100000));
        var entry = {
            id: entryId,
            kind: "screenshot",
            path: p,
            savedPath: String(savedPath || "").trim(),
            mode: String(mode || "screenshot").trim(),
            mime: "image/png",
            timestamp: Qt.formatDateTime(new Date(), "hh:mm:ss AP")
        };

        root.latestItem = entry;
        root.captureSeq += 1;
        if (!root.drawerOpen) {
            root.chipVisible = true;
            chipHideTimer.restart();
        }
        Clipboard.ingestScreenshot(p, mode, savedPath, entryId);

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
        root.chipVisible = false;
        Clipboard.openDrawer();
    }

    function closeDrawer() {
        Clipboard.closeDrawer();
    }

    function dismissChip() {
        root.chipVisible = false;
    }

    function copyItem(item) {
        Clipboard.copyItem(item, false);
    }

    function annotateItem(item) {
        root.chipVisible = false;
        Clipboard.annotateItem(item);
    }

    function saveItem(item) {
        Clipboard.saveItem(item);
    }

    function openFolder() {
        root.chipVisible = false;
        Clipboard.openFolder();
    }

    function deleteItem(item) {
        Clipboard.deleteItem(item);
    }

    function clearAll() {
        root.chipVisible = false;
        Clipboard.clearTab("screenshot");
    }

    function statusJson() {
        return JSON.stringify({
            count: root.items.length,
            totalClipboardCount: Clipboard.items.length,
            chipVisible: root.chipVisible,
            drawerOpen: root.drawerOpen,
            latest: root.latestItem,
            cacheDir: root.cacheDir
        });
    }
}
