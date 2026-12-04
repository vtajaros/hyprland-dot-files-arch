import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../theme"
import "../services"

// Bottom-right Android-style floating screenshot preview chip.
// Appears for ~2.6s after capture (paused on hover), clickable to open the full drawer.
PanelWindow {
    id: root

    readonly property var item: Screenshots.latestItem

    visible: (Screenshots.chipVisible || chipCard.opacity > 0.01) && item !== null
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "qs-screenshot-chip"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        bottom: true
        right: true
    }

    margins {
        bottom: (ShellConfig.barPosition === "bottom") ? (Metrics.reservedStrip + 20) : (ShellConfig.frameInsetBottom + 20)
        right: (ShellConfig.barPosition === "right") ? (Metrics.reservedStrip + 20) : (ShellConfig.frameInsetRight + 20)
    }

    function _encodeFileUrl(p) {
        return "file://" + String(p || "").split("/").map(function(seg) {
            return encodeURIComponent(seg);
        }).join("/");
    }

    implicitWidth: 220
    implicitHeight: 172

    Rectangle {
        id: chipCard
        width: 220
        height: 172
        radius: ShellConfig.popupRadius
        color: Colors.alpha(Colors.shellBg, ShellConfig.barOpacity)
        border.width: Metrics.borderSize
        border.color: Metrics.borderSize > 0 ? Colors.border : "transparent"
        opacity: Screenshots.chipVisible ? 1.0 : 0.0

        transform: Translate {
            x: Screenshots.chipVisible ? 0 : 28
            Behavior on x { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
        }

        Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: 200 } }

        HoverHandler {
            onHoveredChanged: Screenshots.chipHovered = hovered
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            // Thumbnail preview (click opens full drawer)
            Rectangle {
                id: thumbBox
                Layout.fillWidth: true
                Layout.preferredHeight: 112
                radius: 8
                color: Colors.surface
                border.width: 1
                border.color: thumbMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.accent, 0.25)
                clip: true

                Behavior on border.color { ColorAnimation { duration: 120 } }

                Image {
                    anchors.fill: parent
                    source: root.item ? root._encodeFileUrl(root.item.path) : ""
                    asynchronous: true
                    cache: false
                    sourceSize.width: 196
                    sourceSize.height: 112
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                }

                MouseArea {
                    id: thumbMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Screenshots.openDrawer()
                }

                // Top-left status pill
                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.margins: 6
                    implicitWidth: statusPillLbl.implicitWidth + 12
                    implicitHeight: 20
                    radius: 6
                    color: Colors.alpha(Colors.bg, 0.85)
                    border.width: 1
                    border.color: Colors.alpha(Colors.accent, 0.4)

                    Text {
                        id: statusPillLbl
                        anchors.centerIn: parent
                        text: Screenshots.statusBanner !== ""
                            ? Screenshots.statusBanner
                            : ("󰄬 " + Screenshots.modeLabel(root.item ? root.item.mode : ""))
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: Colors.accent
                    }
                }

                // Top-right dismiss button
                Rectangle {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 6
                    width: 20
                    height: 20
                    radius: 10
                    color: dismissMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.bg, 0.85)
                    border.width: 1
                    border.color: Colors.alpha(Colors.accent, 0.4)

                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        anchors.centerIn: parent
                        text: "󰅖"
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        color: dismissMouse.containsMouse ? Colors.bg : Colors.fg
                    }

                    MouseArea {
                        id: dismissMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Screenshots.dismissChip()
                    }
                }

                // Bottom-right drawer count hint
                Rectangle {
                    visible: Screenshots.items.length > 1
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    anchors.margins: 6
                    implicitWidth: countHintLbl.implicitWidth + 10
                    implicitHeight: 18
                    radius: 5
                    color: Colors.alpha(Colors.bg, 0.85)
                    border.width: 1
                    border.color: Colors.alpha(Colors.accent, 0.35)

                    Text {
                        id: countHintLbl
                        anchors.centerIn: parent
                        text: "󰋩 " + Screenshots.items.length
                        font.family: Metrics.fontMain
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        color: Colors.fg
                    }
                }
            }

            // Quick actions row: Copy | Annotate | Save
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                spacing: 6

                Repeater {
                    model: [
                        {
                            key: "copy",
                            icon: "󰆏",
                            label: "Copy",
                            done: false
                        },
                        {
                            key: "edit",
                            icon: "󰏫",
                            label: "Edit",
                            done: false
                        },
                        {
                            key: "save",
                            icon: (root.item && root.item.savedPath) ? "󰄬" : "󰆓",
                            label: (root.item && root.item.savedPath) ? "Saved" : "Save",
                            done: !!(root.item && root.item.savedPath)
                        }
                    ]

                    Rectangle {
                        id: chipActionBtn
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 7
                        color: actionMouse.containsMouse
                            ? Colors.accent
                            : (modelData.done ? Colors.alpha(Colors.accent, 0.22) : Colors.surface)
                        border.width: 1
                        border.color: Colors.alpha(Colors.accent, actionMouse.containsMouse ? 0.9 : 0.35)

                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            anchors.centerIn: parent
                            text: chipActionBtn.modelData.icon + " " + chipActionBtn.modelData.label
                            font.family: Metrics.fontMain
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: actionMouse.containsMouse ? Colors.bg : Colors.accent
                        }

                        MouseArea {
                            id: actionMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!root.item) return;
                                if (chipActionBtn.modelData.key === "copy") Screenshots.copyItem(root.item);
                                else if (chipActionBtn.modelData.key === "edit") Screenshots.annotateItem(root.item);
                                else if (chipActionBtn.modelData.key === "save") Screenshots.saveItem(root.item);
                            }
                        }
                    }
                }
            }
        }
    }
}
