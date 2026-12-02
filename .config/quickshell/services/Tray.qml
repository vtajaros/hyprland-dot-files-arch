pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray

// SystemTray wrapper with monochrome theme overrides and smart fallback.
Singleton {
    id: root

    readonly property var rawItems: (SystemTray.items && SystemTray.items.values) ? SystemTray.items.values : []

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

    readonly property string papirusPanelDir: "file:///usr/share/icons/Papirus-Dark/22x22/panel/"

    readonly property var monochromeOverrides: [
        { match: ["qbittorrent"], source: papirusPanelDir + "qbittorrent-tray.svg" },
        { match: ["zoom"], source: Qt.resolvedUrl("../assets/tray/zoom-tray.svg") },
        { match: ["discord", "vesktop"], source: papirusPanelDir + "discord-tray.svg" },
        { match: ["steam"], source: papirusPanelDir + "steam_tray_mono.svg" },
        { match: ["obs"], source: papirusPanelDir + "obs-tray.svg" },
        { match: ["telegram"], source: papirusPanelDir + "telegram-panel.svg" },
        { match: ["spotify"], source: papirusPanelDir + "spotify-indicator.svg" },
        { match: ["slack"], source: papirusPanelDir + "slack-indicator.svg" },
        { match: ["vlc"], source: papirusPanelDir + "vlc-panel.svg" },
        { match: ["dropbox"], source: papirusPanelDir + "dropboxstatus-logo.svg" },
        { match: ["flameshot"], source: papirusPanelDir + "flameshot-tray.svg" },
        { match: ["bitwarden"], source: papirusPanelDir + "bitwarden-tray.svg" },
        { match: ["copyq"], source: papirusPanelDir + "copyq-normal.svg" },
        { match: ["syncthing"], source: papirusPanelDir + "si-syncthing-idle.svg" }
    ]

    function iconBaseName(item) {
        if (!item) return "";
        return String(item.icon || "").split("?")[0].toLowerCase();
    }

    function hasThemedMonochromeIcon(item) {
        var name = iconBaseName(item);
        if (name === "" || name.indexOf("image://qsimage/") === 0) {
            return false;
        }
        var markers = [
            "-symbolic",
            "-mono",
            "_mono",
            "-tray",
            "-panel",
            "-indicator",
            "dropboxstatus-",
            "si-syncthing-",
            "copyq-"
        ];
        for (var i = 0; i < markers.length; i++) {
            if (name.indexOf(markers[i]) !== -1) return true;
        }
        return false;
    }

    function findOverride(item) {
        if (!item) return "";
        var haystack = (
            String(item.id || "") + " " +
            String(item.title || "") + " " +
            String(item.tooltipTitle || "") + " " +
            iconBaseName(item)
        ).toLowerCase();

        for (var i = 0; i < monochromeOverrides.length; i++) {
            var entry = monochromeOverrides[i];
            for (var j = 0; j < entry.match.length; j++) {
                if (haystack.indexOf(entry.match[j]) !== -1) {
                    return entry.source;
                }
            }
        }
        return "";
    }

    function iconSource(item) {
        if (!item) return "";
        if (hasThemedMonochromeIcon(item)) {
            return String(item.icon || "");
        }
        var ov = findOverride(item);
        if (ov !== "") return ov;
        return String(item.icon || "");
    }

    function isMonochrome(item) {
        if (!item) return false;
        return hasThemedMonochromeIcon(item) || findOverride(item) !== "";
    }

    function _tokenMatch(haystack, token) {
        if (!haystack || !token) return false;
        var re = new RegExp("(^|[^a-z0-9])" + token + "([^a-z0-9]|$)");
        return re.test(haystack);
    }

    function _findMenuOverride(menuItem, trayItem) {
        if (!menuItem) return "";
        var rawIcon = iconBaseName({ icon: String(menuItem.icon || "") });
        var iconFile = rawIcon.split("/").pop();
        var appHaystack = trayItem ? (
            String(trayItem.id || "") + " " +
            String(trayItem.title || "") + " " +
            String(trayItem.tooltipTitle || "") + " " +
            iconBaseName(trayItem)
        ).toLowerCase() : "";

        for (var i = 0; i < monochromeOverrides.length; i++) {
            var entry = monochromeOverrides[i];
            for (var j = 0; j < entry.match.length; j++) {
                var tok = entry.match[j];
                if (_tokenMatch(iconFile, tok) || _tokenMatch(appHaystack, tok)) {
                    return entry.source;
                }
            }
        }
        return "";
    }

    function menuIconSource(menuItem, trayItem) {
        if (!menuItem) return "";
        var raw = String(menuItem.icon || "");
        if (raw === "") return "";
        var probe = { icon: raw };
        if (hasThemedMonochromeIcon(probe)) return raw;
        var ov = _findMenuOverride(menuItem, trayItem);
        if (ov !== "") return ov;
        return raw;
    }

    function isMenuIconMonochrome(menuItem, trayItem) {
        if (!menuItem) return false;
        var raw = String(menuItem.icon || "");
        if (raw === "") return false;
        var probe = { icon: raw };
        return hasThemedMonochromeIcon(probe) || _findMenuOverride(menuItem, trayItem) !== "";
    }

    function isSymbolic(item) {
        return isMonochrome(item);
    }

    function isTintable(item) {
        return isMonochrome(item);
    }

    function isAttention(item) {
        return Boolean(item && item.status === Status.NeedsAttention);
    }

    function isRecording(item) {
        return Boolean(item && iconBaseName(item).indexOf("obs-tray-active") !== -1);
    }

    // Monochrome/panel SVGs include built-in padding; unmapped full-bleed pixmaps need slight downscaling.
    function iconSize(item) {
        return isMonochrome(item) ? 16 : 14;
    }

    function tooltipFor(item) {
        if (!item) return "";
        return item.tooltipTitle || item.title || item.id || "";
    }
}
