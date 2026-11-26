pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray

// SystemTray wrapper adapted from Omarchy's Tray.qml patterns.
Singleton {
    id: root

    readonly property var rawItems: SystemTray.items ? SystemTray.items.values : []

    readonly property var items: {
        var list = [];
        for (var i = 0; i < rawItems.length; i++) {
            var item = rawItems[i];
            if (!item || item.status === Status.Passive) continue;
            list.push(item);
        }
        return list;
    }

    readonly property int count: items.length

    function iconSource(item) {
        return item ? String(item.icon || "") : "";
    }

    readonly property var tintableApps: ["discord", "obs", "steam", "slack", "spotify", "dropbox", "telegram"]

    function isSymbolic(item) {
        if (!item) return false;
        var name = String(item.icon || "").split("?")[0];
        return name.slice(-9) === "-symbolic";
    }

    function isTintable(item) {
        if (!item) return false;
        var name = String(item.icon || "").split("?")[0].toLowerCase();
        if (name.slice(-9) === "-symbolic" || name.indexOf("-symbolic") !== -1 || name.indexOf("-mono") !== -1 || name.indexOf("_mono") !== -1) {
            return true;
        }

        var haystack = (
            String(item.id || "") + " " +
            String(item.title || "") + " " +
            String(item.tooltipTitle || "") + " " +
            name
        ).toLowerCase();
        for (var i = 0; i < tintableApps.length; i++) {
            if (haystack.indexOf(tintableApps[i]) !== -1) return true;
        }
        return false;
    }

    // Symbolic/mono icons have built-in padding; full-bleed app icons need slight downscaling to match visual weight.
    function iconSize(item) {
        return isTintable(item) ? 15 : 12;
    }

    function tooltipFor(item) {
        if (!item) return "";
        return item.tooltipTitle || item.title || item.id || "";
    }
}
