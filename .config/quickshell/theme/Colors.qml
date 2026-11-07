pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property color bg: adapter.bg
    property color surface: adapter.surface
    property color elevated: adapter.elevated
    property color fg: adapter.fg
    property color foreground: adapter.fg
    property color muted: adapter.muted
    property color accent: adapter.accent
    property color secondary: adapter.secondary
    property color warning: adapter.warning
    property color critical: adapter.critical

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
