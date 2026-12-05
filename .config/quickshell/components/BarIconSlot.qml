import QtQuick
import Qt5Compat.GraphicalEffects
import "../theme"

// Uniform hardware group icon/label slot adapted from Omarchy's BarIconButton slot pattern
// while preserving Waybar's exact 0 6px padding, hover color, dimmed state, and critical blink.
Item {
    id: root

    property string text: ""
    property url iconSource: ""
    property int iconSize: 15
    property string tooltipText: ""
    property bool dimmed: false
    property bool warning: false
    property bool alert: false
    property bool critical: false
    property color customColor: "transparent"
    property color customHoverColor: "transparent"
    property string iconStyle: "tinted"
    property int paddingX: 6
    property int fontSize: Metrics.fontSize
    property bool showBadge: false
    property color badgeColor: Colors.notifRed
    property color badgeBorderColor: Colors.shellBg

    readonly property bool hasIcon: iconSource.toString() !== ""
    readonly property bool hovered: mouseArea.containsMouse

    signal clicked(var mouse)
    signal rightClicked(var mouse)
    signal middleClicked(var mouse)
    signal scrolled(int delta)
    signal hoverChanged(bool isHovered)

    implicitWidth: visible ? ((hasIcon ? iconSize : label.implicitWidth) + paddingX * 2) : 0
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
        if (customColor.a > 0) {
            if (hovered) return customHoverColor.a > 0 ? customHoverColor : Colors.mix(customColor, Colors.fg, 0.22);
            return customColor;
        }
        if (hovered) return Colors.alpha(Colors.fg, 0.95);
        if (critical) return blinkPhase ? Colors.fg : Colors.critical;
        if (alert) return Colors.critical;
        if (warning) return Colors.warning;
        if (dimmed) return Colors.alpha(Colors.accent, 0.48);
        if (iconStyle === "original") return Colors.fg;
        if (iconStyle === "tinted") return Colors.mix(Colors.fg, Colors.accent, 0.55);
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

    Image {
        id: iconImage
        width: root.iconSize
        height: root.iconSize
        anchors.centerIn: parent
        source: root.iconSource
        fillMode: Image.PreserveAspectFit
        sourceSize.width: Math.round(root.iconSize * Screen.devicePixelRatio)
        sourceSize.height: Math.round(root.iconSize * Screen.devicePixelRatio)
        smooth: true
        visible: false
    }

    ColorOverlay {
        anchors.fill: iconImage
        source: iconImage
        visible: root.hasIcon
        color: Qt.rgba(root.textColor.r, root.textColor.g, root.textColor.b, 1.0)
        opacity: root.textColor.a

        Behavior on color {
            ColorAnimation { duration: 200; easing.type: Easing.OutCubic }
        }
        Behavior on opacity {
            NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
        }
    }

    Text {
        id: label
        anchors.centerIn: parent
        visible: !root.hasIcon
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

    Rectangle {
        id: badgeDot
        readonly property Item targetItem: root.hasIcon ? iconImage : label
        visible: opacity > 0.01
        opacity: root.showBadge ? 1.0 : 0.0
        scale: root.showBadge ? 1.0 : 0.4
        width: 8
        height: 8
        radius: 4
        color: root.badgeColor
        border.width: 1.5
        border.color: root.badgeBorderColor
        anchors.top: targetItem.top
        anchors.right: targetItem.right
        anchors.topMargin: 2
        anchors.rightMargin: -4

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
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
