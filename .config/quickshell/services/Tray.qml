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

    function isSymbolic(item) {
        if (!item) return false;
        var name = String(item.icon || "").split("?")[0];
        return name.slice(-9) === "-symbolic";
    }

    function tooltipFor(item) {
        if (!item) return "";
        return item.tooltipTitle || item.title || item.id || "";
    }
}
