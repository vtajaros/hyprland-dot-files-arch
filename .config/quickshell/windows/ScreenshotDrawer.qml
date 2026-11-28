import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../theme"
import "../services"

// Wallpaper-themed Screenshot Drawer toggled via Super+F1 or clicking the ScreenshotChip.
// Lists up to 20 recent captures with Copy, Annotate (Spectacle), Save, Open Folder, Delete, and Clear All.
PanelWindow {
    id: root

    visible: Screenshots.drawerOpen || drawerCard.opacity > 0.01
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "qs-screenshot-drawer"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: Screenshots.drawerOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    Item {
        anchors.fill: parent
        focus: Screenshots.drawerOpen
        Keys.onEscapePressed: Screenshots.closeDrawer()

        // Click outside drawer to close
        MouseArea {
            anchors.fill: parent
            enabled: Screenshots.drawerOpen
            onClicked: Screenshots.closeDrawer()
        }

        Rectangle {
            id: drawerCard
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 16
            anchors.bottomMargin: 16
            width: 400
            height: Math.min(parent.height - 84, 580)
            radius: 12
            color: Colors.alpha(Colors.bg, 0.94)
            border.width: 2
            border.color: Colors.alpha(Colors.accent, 0.45)
            opacity: Screenshots.drawerOpen ? 1.0 : 0.0

            transform: Translate {
                x: Screenshots.drawerOpen ? 0 : 36
                Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }

            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 200 } }

            // Block click-through to backdrop
            MouseArea {
                anchors.fill: parent
                onClicked: {}
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 8

                // ---------------- Header ----------------
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: "󰄀  Screenshots"
                        font.family: Metrics.fontMain
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        color: Colors.accent
                    }

                    Rectangle {
                        implicitWidth: countBadgeLbl.implicitWidth + 10
                        implicitHeight: 18
                        radius: 5
                        color: Colors.alpha(Colors.accent, 0.16)

                        Text {
                            id: countBadgeLbl
                            anchors.centerIn: parent
                            text: String(Screenshots.items.length)
                            font.family: Metrics.fontMain
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: Colors.accent
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Open Folder Button
                    Rectangle {
                        implicitWidth: folderLbl.implicitWidth + 14
                        implicitHeight: 24
                        radius: 6
                        color: folderMouse.containsMouse ? Colors.accent : Colors.surface
                        border.width: 1
                        border.color: Colors.alpha(Colors.accent, 0.4)

                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            id: folderLbl
                            anchors.centerIn: parent
                            text: "󰉋 Folder"
                            font.family: Metrics.fontMain
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: folderMouse.containsMouse ? Colors.bg : Colors.accent
                        }

                        MouseArea {
                            id: folderMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Screenshots.openFolder()
                        }
                    }

                    // Clear All Button
                    Rectangle {
                        visible: Screenshots.items.length > 0
                        implicitWidth: clearLbl.implicitWidth + 12
                        implicitHeight: 24
                        radius: 6
                        color: clearMouse.containsMouse ? Colors.critical : Colors.surface
                        border.width: 1
                        border.color: Colors.alpha(clearMouse.containsMouse ? Colors.critical : Colors.accent, 0.4)

                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            id: clearLbl
                            anchors.centerIn: parent
                            text: "󰆴 Clear"
                            font.family: Metrics.fontMain
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: clearMouse.containsMouse ? Colors.bg : Colors.muted
                        }

                        MouseArea {
                            id: clearMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Screenshots.clearAll()
                        }
                    }

                    // Close Button
                    Rectangle {
                        width: 24
                        height: 24
                        radius: 6
                        color: closeMouse.containsMouse ? Colors.accent : Colors.surface
                        border.width: 1
                        border.color: Colors.alpha(Colors.accent, 0.4)

                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            anchors.centerIn: parent
                            text: "󰅖"
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            color: closeMouse.containsMouse ? Colors.bg : Colors.fg
                        }

                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Screenshots.closeDrawer()
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Colors.alpha(Colors.accent, 0.3)
                }

                // Feedback line
                Text {
                    visible: Screenshots.statusBanner !== ""
                    text: "󰄬 " + Screenshots.statusBanner
                    font.family: Metrics.fontMain
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: Colors.accent
                    Layout.fillWidth: true
                }

                // Empty State
                Item {
                    visible: Screenshots.items.length === 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Column {
                        anchors.centerIn: parent
                        spacing: 8

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "󰄀"
                            font.family: Metrics.fontMain
                            font.pixelSize: 32
                            color: Colors.alpha(Colors.accent, 0.55)
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "No recent screenshots"
                            font.family: Metrics.fontMain
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: Colors.fg
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Press Print or Super+Shift+S to capture"
                            font.family: Metrics.fontMain
                            font.pixelSize: 10
                            color: Colors.muted
                        }
                    }
                }

                // ---------------- Scrollable Capture List ----------------
                Flickable {
                    id: drawerFlick
                    visible: Screenshots.items.length > 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: listCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: listCol
                        width: drawerFlick.width
                        spacing: 10

                        Repeater {
                            model: Screenshots.items

                            Rectangle {
                                id: shotCard
                                required property var modelData

                                Layout.fillWidth: true
                                implicitHeight: shotCol.implicitHeight + 16
                                radius: 10
                                color: cardHover.hovered ? Colors.elevated : Colors.surface
                                border.width: 1
                                border.color: Colors.alpha(Colors.accent, cardHover.hovered ? 0.55 : 0.25)

                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }

                                HoverHandler { id: cardHover }

                                ColumnLayout {
                                    id: shotCol
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 8

                                    // Thumbnail preview (click to Copy)
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 128
                                        radius: 7
                                        color: Colors.bg
                                        clip: true

                                        Image {
                                            anchors.fill: parent
                                            source: shotCard.modelData ? ("file://" + shotCard.modelData.path) : ""
                                            asynchronous: true
                                            cache: false
                                            fillMode: Image.PreserveAspectCrop
                                            smooth: true
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Screenshots.copyItem(shotCard.modelData)
                                        }

                                        // Top-left mode + time pill
                                        Rectangle {
                                            anchors.top: parent.top
                                            anchors.left: parent.left
                                            anchors.margins: 6
                                            implicitWidth: metaLbl.implicitWidth + 12
                                            implicitHeight: 19
                                            radius: 5
                                            color: Colors.alpha(Colors.bg, 0.85)
                                            border.width: 1
                                            border.color: Colors.alpha(Colors.accent, 0.35)

                                            Text {
                                                id: metaLbl
                                                anchors.centerIn: parent
                                                text: Screenshots.modeLabel(shotCard.modelData.mode) + " • " + (shotCard.modelData.timestamp || "")
                                                font.family: Metrics.fontMain
                                                font.pixelSize: 9
                                                font.weight: Font.DemiBold
                                                color: Colors.fg
                                            }
                                        }

                                        // Top-right Saved badge
                                        Rectangle {
                                            visible: !!(shotCard.modelData && shotCard.modelData.savedPath)
                                            anchors.top: parent.top
                                            anchors.right: parent.right
                                            anchors.margins: 6
                                            implicitWidth: savedPillLbl.implicitWidth + 10
                                            implicitHeight: 19
                                            radius: 5
                                            color: Colors.alpha(Colors.accent, 0.9)

                                            Text {
                                                id: savedPillLbl
                                                anchors.centerIn: parent
                                                text: "󰄬 Saved"
                                                font.family: Metrics.fontMain
                                                font.pixelSize: 9
                                                font.weight: Font.Bold
                                                color: Colors.bg
                                            }
                                        }
                                    }

                                    // Action buttons row
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        // Copy
                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 26
                                            radius: 6
                                            color: copyBtnMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.accent, 0.14)
                                            border.width: 1
                                            border.color: Colors.alpha(Colors.accent, 0.35)
                                            Behavior on color { ColorAnimation { duration: 120 } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰆏 Copy"
                                                font.family: Metrics.fontMain
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                                color: copyBtnMouse.containsMouse ? Colors.bg : Colors.accent
                                            }

                                            MouseArea {
                                                id: copyBtnMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Screenshots.copyItem(shotCard.modelData)
                                            }
                                        }

                                        // Annotate
                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 26
                                            radius: 6
                                            color: editBtnMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.accent, 0.14)
                                            border.width: 1
                                            border.color: Colors.alpha(Colors.accent, 0.35)
                                            Behavior on color { ColorAnimation { duration: 120 } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰏫 Annotate"
                                                font.family: Metrics.fontMain
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                                color: editBtnMouse.containsMouse ? Colors.bg : Colors.accent
                                            }

                                            MouseArea {
                                                id: editBtnMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Screenshots.annotateItem(shotCard.modelData)
                                            }
                                        }

                                        // Save
                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 26
                                            radius: 6
                                            color: saveBtnMouse.containsMouse
                                                ? Colors.accent
                                                : (shotCard.modelData.savedPath ? Colors.alpha(Colors.accent, 0.24) : Colors.alpha(Colors.accent, 0.14))
                                            border.width: 1
                                            border.color: Colors.alpha(Colors.accent, 0.35)
                                            Behavior on color { ColorAnimation { duration: 120 } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: shotCard.modelData.savedPath ? "󰄬 Saved" : "󰆓 Save"
                                                font.family: Metrics.fontMain
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                                color: saveBtnMouse.containsMouse ? Colors.bg : Colors.accent
                                            }

                                            MouseArea {
                                                id: saveBtnMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Screenshots.saveItem(shotCard.modelData)
                                            }
                                        }

                                        // Delete
                                        Rectangle {
                                            width: 28
                                            height: 26
                                            radius: 6
                                            color: delBtnMouse.containsMouse ? Colors.critical : Colors.alpha(Colors.muted, 0.12)
                                            border.width: 1
                                            border.color: Colors.alpha(delBtnMouse.containsMouse ? Colors.critical : Colors.muted, 0.3)
                                            Behavior on color { ColorAnimation { duration: 120 } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰆴"
                                                font.family: Metrics.fontMain
                                                font.pixelSize: 11
                                                color: delBtnMouse.containsMouse ? Colors.bg : Colors.muted
                                            }

                                            MouseArea {
                                                id: delBtnMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Screenshots.deleteItem(shotCard.modelData)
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
    }
}
