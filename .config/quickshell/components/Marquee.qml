import QtQuick
import "../theme"

// Smooth hardware-accelerated pixel-scrolling marquee for the top bar MPRIS pill.
// - Stationary prefixIcon on the left
// - Bounded viewport (`maxTextWidth: 220`, `clip: true`)
// - Static elided Text when paused or when text fits within maxTextWidth
// - Dual side-by-side Text items separated by "   •   " driven by a continuous
//   linear NumberAnimation (~38 px/s) when playing and overflowing
Item {
    id: root

    property string rawText: ""
    property string prefixIcon: ""
    property bool playing: false
    property int maxTextWidth: 220
    property real pixelsPerSecond: 38.0
    property string separator: "   \u2022   "

    readonly property color contentColor: root.playing ? Colors.accent : Colors.alpha(Colors.fg, 0.55)
    readonly property real fullTextWidth: Math.ceil(measureText.implicitWidth)
    readonly property real sepWidth: Math.ceil(measureSep.implicitWidth)
    readonly property real viewportWidth: Math.min(root.maxTextWidth, fullTextWidth)
    readonly property bool shouldScroll: root.playing && fullTextWidth > root.maxTextWidth

    implicitWidth: (prefixLabel.visible ? (prefixLabel.implicitWidth + 7) : 0) + viewportWidth
    implicitHeight: Math.max(prefixLabel.implicitHeight, measureText.implicitHeight, 20)

    Text {
        id: measureText
        visible: false
        text: root.rawText
        textFormat: Text.PlainText
        font.family: Metrics.fontMain
        font.pixelSize: Metrics.fontSize
        font.weight: Metrics.fontWeight
    }

    Text {
        id: measureSep
        visible: false
        text: root.separator
        textFormat: Text.PlainText
        font.family: Metrics.fontMain
        font.pixelSize: Metrics.fontSize
        font.weight: Metrics.fontWeight
    }

    Text {
        id: prefixLabel
        visible: root.prefixIcon !== ""
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: root.prefixIcon
        textFormat: Text.PlainText
        font.family: Metrics.fontMain
        font.pixelSize: Metrics.fontSize
        font.weight: Metrics.fontWeight
        color: root.contentColor

        Behavior on color { ColorAnimation { duration: 200 } }
    }

    Item {
        id: viewport
        anchors.left: prefixLabel.visible ? prefixLabel.right : parent.left
        anchors.leftMargin: prefixLabel.visible ? 7 : 0
        anchors.verticalCenter: parent.verticalCenter
        width: root.viewportWidth
        height: parent.height
        clip: true

        // Static / elided single label when paused or when text fits
        Text {
            visible: !root.shouldScroll
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.rawText
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font.family: Metrics.fontMain
            font.pixelSize: Metrics.fontSize
            font.weight: Metrics.fontWeight
            color: root.contentColor

            Behavior on color { ColorAnimation { duration: 200 } }
        }

        // Seamless hardware-accelerated pixel marquee when playing & overflowing
        Row {
            id: scrollRow
            visible: root.shouldScroll
            height: parent.height
            x: 0

            onVisibleChanged: {
                if (!visible) x = 0;
            }

            Connections {
                target: root
                function onRawTextChanged() {
                    scrollAnim.restart();
                }
            }

            Text {
                id: firstCopy
                anchors.verticalCenter: parent.verticalCenter
                text: root.rawText
                textFormat: Text.PlainText
                font.family: Metrics.fontMain
                font.pixelSize: Metrics.fontSize
                font.weight: Metrics.fontWeight
                color: root.contentColor
            }

            Text {
                id: sepCopy
                anchors.verticalCenter: parent.verticalCenter
                text: root.separator
                textFormat: Text.PlainText
                font.family: Metrics.fontMain
                font.pixelSize: Metrics.fontSize
                font.weight: Metrics.fontWeight
                color: root.contentColor
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.rawText
                textFormat: Text.PlainText
                font.family: Metrics.fontMain
                font.pixelSize: Metrics.fontSize
                font.weight: Metrics.fontWeight
                color: root.contentColor
            }

            NumberAnimation on x {
                id: scrollAnim
                from: 0
                to: -(root.fullTextWidth + root.sepWidth)
                duration: Math.max(1000, Math.round(((root.fullTextWidth + root.sepWidth) / root.pixelsPerSecond) * 1000))
                loops: Animation.Infinite
                running: root.visible && root.shouldScroll
            }
        }
    }
}
