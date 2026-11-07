import QtQuick
import "../theme"

// Uniform hardware group icon/label slot adapted from Omarchy's BarIconButton slot pattern
// while preserving Waybar's exact 0 6px padding, hover color, dimmed state, and critical blink.
Item {
    id: root

    property string text: ""
    property string tooltipText: ""
    property bool dimmed: false
    property bool warning: false
    property bool critical: false
    property int paddingX: 6
    property int fontSize: Metrics.fontSize

    readonly property bool hovered: mouseArea.containsMouse

    signal clicked(var mouse)
    signal rightClicked(var mouse)
    signal middleClicked(var mouse)
    signal scrolled(int delta)
    signal hoverChanged(bool isHovered)

    implicitWidth: visible ? (label.implicitWidth + paddingX * 2) : 0
    implicitHeight: visible ? Metrics.barHeight : 0

    property bool blinkPhase: false

    Timer {
        interval: 1000
        running: root.visible && root.critical
        repeat: true
        onTriggered: root.blinkPhase = !root.blinkPhase
        onRunningChanged: if (!running) root.blinkPhase = false
    }

    readonly property color textColor: {
        if (hovered) return Colors.alpha(Colors.fg, 0.95);
        if (critical) return blinkPhase ? Colors.fg : Colors.critical;
        if (warning) return Colors.warning;
        if (dimmed) return Colors.alpha(Colors.fg, 0.45);
        return Colors.accent;
    }

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 4
        anchors.bottomMargin: 4
        radius: 6
        color: (root.critical && root.blinkPhase) ? Colors.alpha(Colors.critical, 0.6) : "transparent"
        Behavior on color { ColorAnimation { duration: 200 } }
    }

    Text {
        id: label
        anchors.centerIn: parent
        text: root.text
        textFormat: Text.PlainText
        font.family: Metrics.fontMain
        font.pixelSize: root.fontSize
        font.weight: Metrics.fontWeight
        color: root.textColor
        renderType: Text.NativeRendering

        Behavior on color {
            ColorAnimation { duration: 200; easing.type: Easing.OutCubic }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor

        onContainsMouseChanged: root.hoverChanged(containsMouse)

        onClicked: function(mouse) {
            if (mouse.button === Qt.RightButton) {
                root.rightClicked(mouse);
            } else if (mouse.button === Qt.MiddleButton) {
                root.middleClicked(mouse);
            } else {
                root.clicked(mouse);
            }
        }

        onWheel: function(wheel) {
            var d = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : -wheel.angleDelta.x;
            if (d !== 0) root.scrolled(d > 0 ? 1 : -1);
        }
    }
}
