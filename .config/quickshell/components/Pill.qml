import QtQuick
import "../theme"

// Transparent capsule that tints on hover. Outer size includes the 2px/4px margin.
Item {
    id: root

    default property alias content: contentArea.data
    property bool debug: false
    readonly property bool hovered: mouse.containsMouse

    property int marginX: 4
    property int marginY: 2
    property int paddingX: 10
    property int paddingY: 2

    signal clicked(var mouse)
    signal middleClicked()
    signal rightClicked()
    signal scrolled(int delta)

    implicitWidth: contentArea.implicitWidth + 2 * (paddingX + marginX)
    implicitHeight: contentArea.implicitHeight + 2 * (paddingY + marginY)

    Rectangle {
        id: bg
        anchors.fill: parent
        anchors.leftMargin: root.marginX
        anchors.rightMargin: root.marginX
        anchors.topMargin: root.marginY
        anchors.bottomMargin: root.marginY
        radius: 6
        color: root.hovered ? Colors.alpha(Colors.elevated, 0.4) : "transparent"
        Behavior on color { ColorAnimation { duration: 200 } }
    }

    Item {
        id: contentArea
        anchors.centerIn: parent
        implicitWidth: childrenRect.width
        implicitHeight: childrenRect.height
    }

    MouseArea {
        id: mouse
        anchors.fill: bg
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: function(m) {
            if (m.button === Qt.MiddleButton) {
                root.middleClicked();
            } else if (m.button === Qt.RightButton) {
                root.rightClicked();
            } else {
                root.clicked(m);
            }
        }
        onWheel: function(w) {
            var d = w.angleDelta.y !== 0 ? w.angleDelta.y : -w.angleDelta.x;
            if (d !== 0) root.scrolled(d > 0 ? 1 : -1);
        }
        onContainsMouseChanged: if (root.debug) console.log("[Pill] hovered=" + containsMouse)
    }
}
