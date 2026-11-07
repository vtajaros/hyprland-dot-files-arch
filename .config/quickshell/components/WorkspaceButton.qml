import QtQuick
import "../theme"
import "../services"

// One workspace capsule. Outer size includes the 4px/2px margin.
Item {
    id: root

    required property int wsId
    readonly property bool active: Hyprland.activeWorkspaceId === wsId
    readonly property bool occupied: Hyprland.isOccupied(wsId)
    readonly property bool urgent: Hyprland.isUrgent(wsId)
    readonly property bool hovered: mouse.containsMouse
    property bool debug: false

    readonly property int marginX: 2
    readonly property int marginY: 4
    readonly property int paddingX: 6
    readonly property int paddingY: 1

    implicitWidth: Math.max(14, label.implicitWidth) + 2 * (paddingX + marginX)
    implicitHeight: Math.max(16, label.implicitHeight) + 2 * (paddingY + marginY)

    readonly property color bgColor: urgent ? Colors.warning
        : active ? Colors.alpha(Colors.accent, 0.25)
        : hovered ? Colors.alpha(Colors.accent, 0.20)
        : occupied ? Colors.alpha(Colors.secondary, 0.22)
        : "transparent"

    readonly property color fgColor: urgent ? Colors.bg
        : active ? Colors.accent
        : hovered ? Colors.fg
        : occupied ? Colors.alpha(Colors.fg, 0.9)
        : Colors.alpha(Colors.accent, 0.65)

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: root.marginX
        anchors.rightMargin: root.marginX
        anchors.topMargin: root.marginY
        anchors.bottomMargin: root.marginY
        radius: 6
        color: root.bgColor
        border.width: root.active ? 1 : 0
        border.color: Colors.alpha(Colors.accent, 0.7)

        Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1.0, 0.3, 1.0, 1.0, 1.0] } }
        Behavior on border.color { ColorAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1.0, 0.3, 1.0, 1.0, 1.0] } }

        Text {
            id: label
            anchors.centerIn: parent
            text: root.wsId
            font.family: Metrics.fontMain
            font.pixelSize: 12
            font.weight: root.active ? Font.Bold : Font.DemiBold
            color: root.fgColor
            Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.16, 1.0, 0.3, 1.0, 1.0, 1.0] } }
        }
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
            // wheel up -> previous workspace, wheel down -> next
            Hyprland.cycleWorkspace(w.angleDelta.y > 0 ? -1 : 1);
        }
        onContainsMouseChanged: if (root.debug) console.log("[Workspace " + root.wsId + "] hovered=" + containsMouse)
    }
}
