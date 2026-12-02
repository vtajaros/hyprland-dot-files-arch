import QtQuick
import "../theme"
import "../services"

// One workspace capsule/dot/pill. Outer size includes margin.
Item {
    id: root

    required property int wsId
    readonly property bool active: Hyprland.activeWorkspaceId === wsId
    readonly property bool occupied: Hyprland.isOccupied(wsId)
    readonly property bool urgent: Hyprland.isUrgent(wsId)
    readonly property bool hovered: mouse.containsMouse
    property bool debug: false

    readonly property string wsStyle: ShellConfig.workspaceStyle
    readonly property bool isTextStyle: wsStyle === "numbers" || wsStyle === "roman"
    readonly property var romanNumerals: ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

    readonly property int marginX: 2
    readonly property int marginY: 4
    readonly property int paddingX: 6
    readonly property int paddingY: 1

    readonly property int _longDim: (wsStyle === "dots")
        ? (active ? 22 : (occupied ? 10 : 8))
        : (active ? 28 : 14)
    readonly property int _shortDim: (wsStyle === "dots" && !active && occupied) ? 10 : 8
    readonly property int indicatorW: ShellConfig.isVertical ? _shortDim : _longDim
    readonly property int indicatorH: ShellConfig.isVertical ? _longDim : _shortDim

    visible: ShellConfig.workspaceShowEmpty || root.active || root.occupied || root.urgent

    implicitWidth: visible
        ? (isTextStyle
            ? (Math.max(14, label.implicitWidth) + 2 * (paddingX + marginX))
            : (indicatorW + (wsStyle === "dots" ? 8 : 6)))
        : 0
    implicitHeight: isTextStyle
        ? (Math.max(16, label.implicitHeight) + 2 * (paddingY + marginY))
        : Math.max(24, indicatorH + 8)

    readonly property color bgColor: urgent ? Colors.warning
        : active ? Colors.alpha(Colors.accent, isTextStyle ? 0.25 : 0.95)
        : hovered ? Colors.alpha(Colors.accent, isTextStyle ? 0.20 : 0.65)
        : occupied ? Colors.alpha(Colors.secondary, isTextStyle ? 0.22 : 0.55)
        : (isTextStyle ? "transparent" : Colors.alpha(Colors.accent, 0.26))

    readonly property color fgColor: urgent ? Colors.bg
        : active ? Colors.accent
        : hovered ? Colors.fg
        : occupied ? Colors.alpha(Colors.fg, 0.9)
        : Colors.alpha(Colors.accent, 0.65)

    // Numbers / Roman capsule
    Rectangle {
        visible: root.isTextStyle
        anchors.fill: parent
        anchors.leftMargin: root.marginX
        anchors.rightMargin: root.marginX
        anchors.topMargin: root.marginY
        anchors.bottomMargin: root.marginY
        radius: ShellConfig.workspaceRadius
        color: root.bgColor
        border.width: root.active ? 1 : 0
        border.color: Colors.alpha(Colors.accent, 0.7)

        Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1.0, 0.3, 1.0, 1.0, 1.0] } }
        Behavior on border.color { ColorAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1.0, 0.3, 1.0, 1.0, 1.0] } }

        Text {
            id: label
            anchors.centerIn: parent
            text: (root.wsStyle === "roman" && root.wsId >= 1 && root.wsId <= 10)
                ? root.romanNumerals[root.wsId - 1]
                : String(root.wsId)
            font.family: Metrics.fontMain
            font.pixelSize: 12
            font.weight: root.active ? Font.Bold : Font.DemiBold
            color: root.fgColor
            Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1.0, 0.3, 1.0, 1.0, 1.0] } }
        }
    }

    // Dots / Pills indicator
    Rectangle {
        visible: !root.isTextStyle
        anchors.centerIn: parent
        width: root.indicatorW
        height: root.indicatorH
        radius: (root.wsStyle === "dots") ? (height / 2) : Math.min(ShellConfig.workspaceRadius, height / 2)
        color: root.bgColor

        Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.debug) console.log("[Workspace] click -> " + root.wsId);
            Hyprland.focusWorkspace(root.wsId);
        }
        onWheel: function(w) {
            if (w.angleDelta.y === 0) return;
            // wheel up -> previous workspace, wheel down -> next
            Hyprland.cycleWorkspace(w.angleDelta.y > 0 ? -1 : 1);
        }
        onContainsMouseChanged: if (root.debug) console.log("[Workspace " + root.wsId + "] hovered=" + containsMouse)
    }
}
