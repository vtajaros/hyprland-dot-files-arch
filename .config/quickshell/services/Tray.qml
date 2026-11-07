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

    function isTintable(item) {
        if (!item) return false;
        var name = String(item.icon || "").split("?")[0].toLowerCase();
        if (name.slice(-9) === "-symbolic" || name.indexOf("-symbolic") !== -1 || name.indexOf("-mono") !== -1 || name.indexOf("_mono") !== -1) return true;

        var id = String(item.id || "").toLowerCase();
        var title = String(item.title || "").toLowerCase();
        var tooltip = String(item.tooltipTitle || "").toLowerCase();
        if (id.indexOf("discord") !== -1 || title.indexOf("discord") !== -1 || tooltip.indexOf("discord") !== -1) return true;
        if (id.indexOf("obs") !== -1 || title.indexOf("obs") !== -1 || tooltip.indexOf("obs") !== -1) return true;
        if (id.indexOf("steam") !== -1 || title.indexOf("steam") !== -1 || name.indexOf("steam") !== -1) return true;
        if (id.indexOf("slack") !== -1 || title.indexOf("slack") !== -1 || tooltip.indexOf("slack") !== -1) return true;
        if (id.indexOf("spotify") !== -1 || title.indexOf("spotify") !== -1 || tooltip.indexOf("spotify") !== -1) return true;
        if (id.indexOf("dropbox") !== -1 || title.indexOf("dropbox") !== -1) return true;
        if (id.indexOf("telegram") !== -1 || title.indexOf("telegram") !== -1) return true;
        return false;
    }

    function tooltipFor(item) {
        if (!item) return "";
        return item.tooltipTitle || item.title || item.id || "";
    }
}
