pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property color bg: adapter.bg
    readonly property color surface: mix(adapter.surface, adapter.accent, 0.05)
    readonly property color elevated: mix(adapter.elevated, adapter.accent, 0.05)
    property color fg: adapter.fg
    property color foreground: adapter.fg
    property color muted: adapter.muted
    property color accent: adapter.accent
    property color secondary: adapter.secondary
    property color warning: adapter.warning
    property color critical: adapter.critical
    readonly property color notifRed: "#ef4444"

    function mix(c1, c2, ratio) {
        var a = Qt.color(c1);
        var b = Qt.color(c2);
        var t = Math.max(0, Math.min(1, ratio));
        return Qt.rgba(
            a.r * (1 - t) + b.r * t,
            a.g * (1 - t) + b.g * t,
            a.b * (1 - t) + b.b * t,
            1.0
        );
    }

    readonly property color shellBg: mix(bg, accent, 0.07)
    readonly property color border: mix(bg, accent, 0.38)

    function alpha(c, opacity) {
        var col = Qt.color(c);
        return Qt.rgba(col.r, col.g, col.b, opacity);
    }

    FileView {
        id: colorFile
        path: Qt.resolvedUrl("colors.json")
        watchChanges: true
        onFileChanged: reload()

        JsonAdapter {
            id: adapter
            property color bg: "#121619"
            property color surface: "#1b2126"
            property color elevated: "#2b3238"
            property color fg: "#e0dacc"
            property color muted: "#9c988e"
            property color accent: "#c4bca6"
            property color secondary: "#85867c"
            property color warning: "#d79921"
            property color critical: "#cc241d"
        }
    }
}
