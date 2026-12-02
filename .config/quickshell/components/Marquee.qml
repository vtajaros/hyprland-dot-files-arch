import QtQuick
import "../theme"

// Smooth hardware-accelerated pixel-scrolling marquee for Bar and MediaCard.
// - Optional stationary prefixIcon on the left
// - Supports either bounded bar sizing (`maxTextWidth` + `minScrollWidth`) or parent-driven `fillAvailableWidth`
// - Static elided Text when paused or empty
// - Continuous seamless loop across repeated `[rawText + separator]` tiles whenever playing
Item {
    id: root

    property string rawText: ""
    property string prefixIcon: ""
    property bool playing: false
    property bool alwaysScrollWhenPlaying: true
    property bool fillAvailableWidth: false
    property int maxTextWidth: 220
    property int minScrollWidth: 140
    property int fontSize: Metrics.fontSize
    property int fontWeight: Metrics.fontWeight
    property color playingColor: Colors.accent
    property color pausedColor: Colors.alpha(Colors.fg, 0.55)
    property real pixelsPerSecond: 38.0
    property string separator: "   \u2022   "

    readonly property color contentColor: root.playing ? root.playingColor : root.pausedColor
    readonly property real fullTextWidth: Math.ceil(measureText.implicitWidth)
    readonly property real sepWidth: Math.ceil(measureSep.implicitWidth)
    readonly property real unitWidth: Math.max(1, fullTextWidth + sepWidth)
    readonly property real fittedViewportWidth: (root.rawText === "")
        ? 0
        : Math.min(root.maxTextWidth, Math.max(fullTextWidth, (root.playing && root.alwaysScrollWhenPlaying) ? root.minScrollWidth : 0))
    readonly property real effectiveViewportWidth: root.fillAvailableWidth ? Math.max(0, viewport.width) : fittedViewportWidth
    readonly property bool shouldScroll: root.playing && root.rawText !== "" && effectiveViewportWidth > 0 && (root.alwaysScrollWhenPlaying || fullTextWidth > effectiveViewportWidth)
    readonly property int repeatCopies: Math.max(2, Math.ceil((effectiveViewportWidth + unitWidth) / unitWidth) + 1)

    implicitWidth: (prefixLabel.visible ? (prefixLabel.implicitWidth + 7) : 0) + fittedViewportWidth
    implicitHeight: Math.max(prefixLabel.implicitHeight, measureText.implicitHeight, 20)

    Text {
        id: measureText
        visible: false
        text: root.rawText
        textFormat: Text.PlainText
        font.family: Metrics.fontMain
        font.pixelSize: root.fontSize
        font.weight: root.fontWeight
    }

    Text {
        id: measureSep
        visible: false
        text: root.separator
        textFormat: Text.PlainText
        font.family: Metrics.fontMain
        font.pixelSize: root.fontSize
        font.weight: root.fontWeight
    }

    Text {
        id: prefixLabel
        visible: root.prefixIcon !== ""
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: root.prefixIcon
        textFormat: Text.PlainText
        font.family: Metrics.fontMain
        font.pixelSize: root.fontSize
        font.weight: root.fontWeight
        color: root.contentColor

        Behavior on color { ColorAnimation { duration: 200 } }
    }

    Item {
        id: viewport
        anchors.left: prefixLabel.visible ? prefixLabel.right : parent.left
        anchors.leftMargin: prefixLabel.visible ? 7 : 0
        anchors.right: root.fillAvailableWidth ? parent.right : undefined
        anchors.verticalCenter: parent.verticalCenter
        width: root.fillAvailableWidth ? 0 : root.fittedViewportWidth
        height: parent.height
        clip: true

        // Static / elided single label when paused or when scrolling is disabled
        Text {
            visible: !root.shouldScroll
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.rawText
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font.family: Metrics.fontMain
            font.pixelSize: root.fontSize
            font.weight: root.fontWeight
            color: root.contentColor

            Behavior on color { ColorAnimation { duration: 200 } }
        }

        // Seamless hardware-accelerated pixel marquee across dynamically tiled copies
        Row {
            id: scrollRow
            visible: root.shouldScroll
            height: parent.height
            x: 0

            function syncScroll() {
                scrollAnim.stop();
                x = 0;
                if (root.visible && visible && root.shouldScroll) {
                    scrollAnim.start();
                }
            }

            onVisibleChanged: syncScroll()

            Connections {
                target: root
                function onRawTextChanged() { scrollRow.syncScroll(); }
                function onShouldScrollChanged() { scrollRow.syncScroll(); }
                function onVisibleChanged() { scrollRow.syncScroll(); }
                function onUnitWidthChanged() { scrollRow.syncScroll(); }
            }

            Component.onCompleted: syncScroll()

            Repeater {
                model: root.shouldScroll ? root.repeatCopies : 0

                Row {
                    required property int index
                    height: scrollRow.height

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.rawText
                        textFormat: Text.PlainText
                        font.family: Metrics.fontMain
                        font.pixelSize: root.fontSize
                        font.weight: root.fontWeight
                        color: root.contentColor
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.separator
                        textFormat: Text.PlainText
                        font.family: Metrics.fontMain
                        font.pixelSize: root.fontSize
                        font.weight: root.fontWeight
                        color: root.contentColor
                    }
                }
            }

            NumberAnimation on x {
                id: scrollAnim
                from: 0
                to: -root.unitWidth
                duration: Math.max(1000, Math.round((root.unitWidth / root.pixelsPerSecond) * 1000))
                loops: Animation.Infinite
                running: false
            }
        }
    }
}
