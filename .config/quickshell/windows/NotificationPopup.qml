import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../theme"
import "../services"

// Native Wayland Notification Stack replacing Dunst.
// Supports all 6 screen corners/edges, live HyprDeck settings, blur behind,
// smooth slide/fade transitions, progress bars, action buttons, and true
// 3-sided borders when flush against the left/right screen edge.
PanelWindow {
    id: root

    readonly property string origin: ShellConfig.notifOrigin
    readonly property bool isTop: origin.indexOf("top") === 0
    readonly property bool isBottom: !isTop
    readonly property bool isLeft: origin.indexOf("-left") !== -1
    readonly property bool isRight: origin.indexOf("-right") !== -1
    readonly property bool isCenter: origin.indexOf("-center") !== -1

    readonly property int effOffsetX: Math.max(0, ShellConfig.notifOffsetX)
    readonly property int effOffsetY: Math.max(0, ShellConfig.notifOffsetY)
    readonly property int frameInsetLeft: ShellConfig.frameInsetLeft
    readonly property int frameInsetRight: ShellConfig.frameInsetRight
    readonly property int frameInsetTop: ShellConfig.frameInsetTop
    readonly property int frameInsetBottom: ShellConfig.frameInsetBottom
    readonly property bool hideLeftEdge: ShellConfig.notifFlushEdge && isLeft && effOffsetX === 0
    readonly property bool hideRightEdge: ShellConfig.notifFlushEdge && isRight && effOffsetX === 0

    readonly property real cardOpacity: Math.max(0.35, Math.min(1.0, ShellConfig.barOpacity * (1.0 - ShellConfig.notifTransparency / 100.0)))
    readonly property int gapSize: 8
    readonly property int cardW: ShellConfig.notifWidth

    visible: Notifications.model.count > 0 && !Notifications.drawerOpen
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "qs-popup-notifications"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: root.isTop
        bottom: root.isBottom
        left: root.isLeft
        right: root.isRight
    }

    margins {
        top: root.isTop ? Math.max(root.effOffsetY, root.frameInsetTop + (root.effOffsetY === 0 ? 0 : 8)) : 0
        bottom: root.isBottom ? Math.max(root.effOffsetY, root.frameInsetBottom + (root.effOffsetY === 0 ? 0 : 8)) : 0
        left: root.isLeft ? (root.effOffsetX + root.frameInsetLeft) : 0
        right: root.isRight ? (root.effOffsetX + root.frameInsetRight) : 0
    }

    implicitWidth: root.cardW
    implicitHeight: Math.max(1, stackCol.implicitHeight)

    Column {
        id: stackCol
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: root.isTop ? parent.top : undefined
        anchors.bottom: root.isBottom ? parent.bottom : undefined
        width: root.cardW
        spacing: root.gapSize

        Repeater {
            model: Notifications.model

            Item {
                id: toastSlot
                required property int uid
                required property string summary
                required property string body
                required property string appName
                required property string appIcon
                required property string image
                required property string urgencyKey
                required property bool hasProgress
                required property real progressValue
                required property string actionsJson
                required property bool paused
                required property bool closing

                property bool entered: false
                Component.onCompleted: entered = true

                readonly property bool isVisibleState: entered && !closing
                readonly property int cardH: Math.max(54, contentCol.implicitHeight + 24)
                readonly property int bw: ShellConfig.notifFrameWidth
                readonly property real halfB: bw * 0.5
                readonly property real maxR: Math.max(0, Math.min((width - bw) * 0.5, (cardH - bw) * 0.5))
                readonly property real rL: root.hideLeftEdge ? 0 : Math.min(ShellConfig.notifRadius, maxR)
                readonly property real rR: root.hideRightEdge ? 0 : Math.min(ShellConfig.notifRadius, maxR)

                readonly property real fx0: root.hideLeftEdge ? 0 : halfB
                readonly property real fx1: root.hideRightEdge ? width : (width - halfB)
                readonly property real fy0: halfB
                readonly property real fy1: cardH - halfB

                readonly property bool isCritical: urgencyKey === "critical"
                readonly property color fillCol: isCritical
                    ? Colors.alpha(Colors.mix(Colors.shellBg, Colors.critical, 0.16), Math.min(1.0, root.cardOpacity + 0.06))
                    : Colors.alpha(Colors.shellBg, root.cardOpacity)
                readonly property color borderCol: isCritical ? Colors.critical : Colors.border
                function _encodeFileUrl(p) {
                    return "file://" + String(p || "").split("/").map(function(seg) {
                        return encodeURIComponent(seg);
                    }).join("/");
                }
                readonly property string resolvedIcon: {
                    var src = toastSlot.image !== "" ? toastSlot.image : toastSlot.appIcon;
                    if (!src) return "";
                    if (src.indexOf("://") !== -1) return src;
                    if (src.indexOf("/") === 0) return _encodeFileUrl(src);
                    return Quickshell.iconPath(src, true) || ("image://icon/" + src);
                }
                readonly property var parsedActions: {
                    try {
                        var a = JSON.parse(toastSlot.actionsJson || "[]");
                        return Array.isArray(a) ? a : [];
                    } catch (e) {
                        return [];
                    }
                }

                width: root.cardW
                height: cardH

                Item {
                    id: cardWrap
                    width: toastSlot.width
                    height: toastSlot.cardH
                    opacity: toastSlot.isVisibleState ? 1.0 : 0.0

                    Behavior on opacity {
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }

                    transform: Translate {
                        x: toastSlot.isVisibleState ? 0 : (root.isLeft ? -36 : (root.isRight ? 36 : 0))
                        y: toastSlot.isVisibleState ? 0 : (root.isCenter ? (root.isTop ? -20 : 20) : 0)
                        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                        Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    }

                    // Background Fill Shape (respects open outer corners rL=0 / rR=0)
                    Shape {
                        id: bgShape
                        preferredRendererType: Shape.CurveRenderer
                        anchors.fill: parent

                        ShapePath {
                            strokeColor: "transparent"
                            fillColor: toastSlot.fillCol

                            startX: toastSlot.fx0 + toastSlot.rL
                            startY: toastSlot.fy0

                            PathLine { x: toastSlot.fx1 - toastSlot.rR; y: toastSlot.fy0 }
                            PathArc {
                                x: toastSlot.fx1; y: toastSlot.fy0 + toastSlot.rR
                                radiusX: toastSlot.rR; radiusY: toastSlot.rR
                                direction: PathArc.Clockwise
                            }
                            PathLine { x: toastSlot.fx1; y: toastSlot.fy1 - toastSlot.rR }
                            PathArc {
                                x: toastSlot.fx1 - toastSlot.rR; y: toastSlot.fy1
                                radiusX: toastSlot.rR; radiusY: toastSlot.rR
                                direction: PathArc.Clockwise
                            }
                            PathLine { x: toastSlot.fx0 + toastSlot.rL; y: toastSlot.fy1 }
                            PathArc {
                                x: toastSlot.fx0; y: toastSlot.fy1 - toastSlot.rL
                                radiusX: toastSlot.rL; radiusY: toastSlot.rL
                                direction: PathArc.Clockwise
                            }
                            PathLine { x: toastSlot.fx0; y: toastSlot.fy0 + toastSlot.rL }
                            PathArc {
                                x: toastSlot.fx0 + toastSlot.rL; y: toastSlot.fy0
                                radiusX: toastSlot.rL; radiusY: toastSlot.rL
                                direction: PathArc.Clockwise
                            }
                        }
                    }

                    // Border 1: Open Left Edge (when flush against left screen edge)
                    Shape {
                        visible: toastSlot.bw > 0 && root.hideLeftEdge
                        preferredRendererType: Shape.CurveRenderer
                        anchors.fill: parent

                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: toastSlot.borderCol
                            strokeWidth: toastSlot.bw
                            capStyle: ShapePath.FlatCap
                            joinStyle: ShapePath.RoundJoin

                            startX: 0
                            startY: toastSlot.halfB
                            PathLine { x: toastSlot.width - toastSlot.halfB - toastSlot.rR; y: toastSlot.halfB }
                            PathArc {
                                x: toastSlot.width - toastSlot.halfB; y: toastSlot.halfB + toastSlot.rR
                                radiusX: toastSlot.rR; radiusY: toastSlot.rR
                                direction: PathArc.Clockwise
                            }
                            PathLine { x: toastSlot.width - toastSlot.halfB; y: toastSlot.cardH - toastSlot.halfB - toastSlot.rR }
                            PathArc {
                                x: toastSlot.width - toastSlot.halfB - toastSlot.rR; y: toastSlot.cardH - toastSlot.halfB
                                radiusX: toastSlot.rR; radiusY: toastSlot.rR
                                direction: PathArc.Clockwise
                            }
                            PathLine { x: 0; y: toastSlot.cardH - toastSlot.halfB }
                        }
                    }

                    // Border 2: Open Right Edge (when flush against right screen edge)
                    Shape {
                        visible: toastSlot.bw > 0 && root.hideRightEdge
                        preferredRendererType: Shape.CurveRenderer
                        anchors.fill: parent

                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: toastSlot.borderCol
                            strokeWidth: toastSlot.bw
                            capStyle: ShapePath.FlatCap
                            joinStyle: ShapePath.RoundJoin

                            startX: toastSlot.width
                            startY: toastSlot.halfB
                            PathLine { x: toastSlot.halfB + toastSlot.rL; y: toastSlot.halfB }
                            PathArc {
                                x: toastSlot.halfB; y: toastSlot.halfB + toastSlot.rL
                                radiusX: toastSlot.rL; radiusY: toastSlot.rL
                                direction: PathArc.Counterclockwise
                            }
                            PathLine { x: toastSlot.halfB; y: toastSlot.cardH - toastSlot.halfB - toastSlot.rL }
                            PathArc {
                                x: toastSlot.halfB + toastSlot.rL; y: toastSlot.cardH - toastSlot.halfB
                                radiusX: toastSlot.rL; radiusY: toastSlot.rL
                                direction: PathArc.Counterclockwise
                            }
                            PathLine { x: toastSlot.width; y: toastSlot.cardH - toastSlot.halfB }
                        }
                    }

                    // Border 3: Full 4-sided rounded border (floating / center / edge border visible)
                    Rectangle {
                        visible: toastSlot.bw > 0 && !root.hideLeftEdge && !root.hideRightEdge
                        anchors.fill: parent
                        radius: Math.min(ShellConfig.notifRadius, Math.max(0, Math.min(width, cardH) * 0.5))
                        color: "transparent"
                        border.width: toastSlot.bw
                        border.color: toastSlot.borderCol
                    }

                    // HoverHandler stays hovered even over child action MouseAreas
                    HoverHandler {
                        onHoveredChanged: Notifications.setHovered(toastSlot.uid, hovered)
                    }

                    // Mouse Interaction (left-click dismiss, right-click dismiss all)
                    MouseArea {
                        id: cardMouse
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: function(mouse) {
                            if (mouse.button === Qt.RightButton) {
                                Notifications.dismissAll();
                            } else {
                                Notifications.invokeDefaultOrFocus(toastSlot.uid);
                            }
                        }
                    }

                    ColumnLayout {
                        id: contentCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 12
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            // Optional Icon / Image
                            Item {
                                visible: toastSlot.resolvedIcon !== ""
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 38
                                Layout.alignment: Qt.AlignTop

                                ClippingRectangle {
                                    anchors.fill: parent
                                    radius: Math.min(6, ShellConfig.notifRadius)
                                    color: Metrics.popupSurface

                                    Image {
                                        anchors.fill: parent
                                        source: toastSlot.resolvedIcon
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        smooth: true
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 3

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        Layout.fillWidth: true
                                        text: toastSlot.summary !== "" ? toastSlot.summary : (toastSlot.appName !== "" ? toastSlot.appName : "Notification")
                                        textFormat: Text.PlainText
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 12
                                        font.weight: Font.Bold
                                        color: toastSlot.isCritical ? Colors.critical : Colors.fg
                                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        visible: toastSlot.appName !== "" && toastSlot.summary !== "" && toastSlot.appName !== toastSlot.summary
                                        text: toastSlot.appName
                                        textFormat: Text.PlainText
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 10
                                        color: Colors.alpha(Colors.muted, 0.72)
                                    }
                                }

                                Text {
                                    visible: toastSlot.body !== ""
                                    Layout.fillWidth: true
                                    text: toastSlot.body
                                    textFormat: Text.StyledText
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 11
                                    color: Colors.muted
                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                    maximumLineCount: 4
                                    elide: Text.ElideRight
                                    lineHeight: 1.2
                                }
                            }
                        }

                        // Optional Progress Bar
                        Rectangle {
                            visible: toastSlot.hasProgress
                            Layout.fillWidth: true
                            Layout.preferredHeight: 6
                            radius: 3
                            color: Metrics.popupElevated

                            Rectangle {
                                width: Math.round(parent.width * Math.max(0, Math.min(1, toastSlot.progressValue / 100.0)))
                                height: parent.height
                                radius: 3
                                color: toastSlot.isCritical ? Colors.critical : Colors.accent
                            }
                        }

                        // Optional Notification Action Buttons
                        RowLayout {
                            visible: toastSlot.parsedActions.length > 0
                            Layout.fillWidth: true
                            spacing: 6

                            Repeater {
                                model: toastSlot.parsedActions

                                Rectangle {
                                    id: actBtn
                                    required property var modelData
                                    Layout.preferredHeight: 24
                                    Layout.preferredWidth: actTxt.implicitWidth + 16
                                    radius: 5
                                    color: actMa.containsMouse ? Colors.accent : Metrics.popupSurface
                                    border.width: 1
                                    border.color: actMa.containsMouse ? Colors.accent : Colors.alpha(Colors.accent, 0.45)

                                    Behavior on color { ColorAnimation { duration: 110 } }

                                    Text {
                                        id: actTxt
                                        anchors.centerIn: parent
                                        text: String(actBtn.modelData.text || "Open")
                                        textFormat: Text.PlainText
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                        color: actMa.containsMouse ? Colors.bg : Colors.accent
                                    }

                                    MouseArea {
                                        id: actMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Notifications.invokeAction(toastSlot.uid, String(actBtn.modelData.identifier || ""))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
