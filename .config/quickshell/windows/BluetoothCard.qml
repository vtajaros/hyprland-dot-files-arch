import QtQuick
import QtQuick.Layouts
import Quickshell
import "../theme"
import "../components"
import "../services"

// Native BlueZ Bluetooth Card replacing bluetooth-popup.py.
// Built on PopupPanel.qml with adapter power toggle, discovery scan toggle,
// Blueman shortcut button, and Connected / Paired / Available device lists.
PopupPanel {
    id: root

    panelName: "bluetooth"
    rightAligned: true
    rightMargin: 14
    topOffset: Metrics.reservedStrip + 8
    cardWidth: 340
    cardHeight: 400
    cardRadius: 10
    cardPadding: 14
    morphEnabled: true
    fuseWithBar: true
    overshoot: 1.06
    originWidth: (anchorItem && anchorItem.width > 0) ? anchorItem.width : 180

    onOpenChanged: {
        if (!open) {
            Bluetooth.stopScan();
        }
    }

    component DeviceRow: Rectangle {
        id: devRow
        required property var dev
        Layout.fillWidth: true
        height: 46
        radius: 8
        color: rowHover.containsMouse ? Colors.elevated : Colors.surface
        border.width: dev.connected ? 1 : 0
        border.color: Colors.alpha(Colors.accent, 0.5)

        Behavior on color { ColorAnimation { duration: 120 } }

        MouseArea {
            id: rowHover
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 8

            Text {
                text: devRow.dev.icon
                font.family: Metrics.fontMain
                font.pixelSize: 16
                color: Colors.accent
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: devRow.dev.name
                    font.family: Metrics.fontMain
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Colors.fg
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Text {
                    text: {
                        if (devRow.dev.pending !== "") return devRow.dev.pending;
                        var base = devRow.dev.connected ? "Connected" : (devRow.dev.paired ? "Paired" : "Available");
                        if (devRow.dev.connected && devRow.dev.batteryAvailable) {
                            return base + " • 󰁹 " + devRow.dev.battery + "%";
                        }
                        return base;
                    }
                    font.family: Metrics.fontMain
                    font.pixelSize: 10
                    color: devRow.dev.connected ? Colors.accent : Colors.muted
                }
            }

            Rectangle {
                implicitWidth: actionLbl.implicitWidth + 16
                implicitHeight: 24
                radius: 6
                color: {
                    if (devRow.dev.connected) {
                        return actionMouse.containsMouse ? Colors.critical : Colors.alpha(Colors.critical, 0.16);
                    }
                    return actionMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.accent, 0.16);
                }
                border.width: 1
                border.color: devRow.dev.connected
                    ? Colors.alpha(Colors.critical, 0.45)
                    : Colors.alpha(Colors.accent, 0.45)

                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    id: actionLbl
                    anchors.centerIn: parent
                    text: devRow.dev.connected ? "Disconnect" : (devRow.dev.paired ? "Connect" : "Pair")
                    font.family: Metrics.fontMain
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    color: {
                        if (devRow.dev.connected) {
                            return actionMouse.containsMouse ? Colors.fg : Colors.critical;
                        }
                        return actionMouse.containsMouse ? Colors.bg : Colors.accent;
                    }
                }

                MouseArea {
                    id: actionMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (devRow.dev.connected) {
                            Bluetooth.disconnectDevice(devRow.dev.address);
                        } else {
                            Bluetooth.connectDevice(devRow.dev.address);
                        }
                    }
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        // ---------------- Header: Title + Scan + Blueman + Power Pill ----------------
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: Bluetooth.icon + "  Bluetooth"
                font.family: Metrics.fontMain
                font.pixelSize: 13
                font.weight: Font.Bold
                color: Colors.accent
                Layout.fillWidth: true
            }

            // Scan Toggle Button
            Rectangle {
                visible: Bluetooth.enabled
                implicitWidth: scanLbl.implicitWidth + 14
                implicitHeight: 24
                radius: 6
                color: Bluetooth.discovering || scanMouse.containsMouse ? Colors.accent : Colors.surface
                border.width: 1
                border.color: Colors.alpha(Colors.accent, 0.45)

                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    id: scanLbl
                    anchors.centerIn: parent
                    text: Bluetooth.discovering ? "󰑐 Scanning…" : "󰑐 Scan"
                    font.family: Metrics.fontMain
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: Bluetooth.discovering || scanMouse.containsMouse ? Colors.bg : Colors.accent
                }

                MouseArea {
                    id: scanMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Bluetooth.toggleScan()
                }
            }

            // Blueman Shortcut Button
            Rectangle {
                implicitWidth: 26
                implicitHeight: 24
                radius: 6
                color: bluemanMouse.containsMouse ? Colors.accent : Colors.surface
                border.width: 1
                border.color: Colors.alpha(Colors.accent, 0.45)

                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: "󰒓"
                    font.family: Metrics.fontMain
                    font.pixelSize: 13
                    color: bluemanMouse.containsMouse ? Colors.bg : Colors.accent
                }

                MouseArea {
                    id: bluemanMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.close();
                        Quickshell.execDetached(["blueman-manager"]);
                    }
                }
            }

            // Power Toggle Pill Switch
            Rectangle {
                width: 42
                height: 22
                radius: 11
                color: Bluetooth.enabled ? Colors.accent : Colors.surface
                border.width: 1
                border.color: Bluetooth.enabled ? Colors.accent : Colors.alpha(Colors.accent, 0.4)

                Behavior on color { ColorAnimation { duration: 140 } }

                Rectangle {
                    width: 16
                    height: 16
                    radius: 8
                    anchors.verticalCenter: parent.verticalCenter
                    x: Bluetooth.enabled ? (parent.width - width - 3) : 3
                    color: Bluetooth.enabled ? Colors.bg : Colors.alpha(Colors.fg, 0.8)

                    Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Bluetooth.togglePower()
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Colors.alpha(Colors.accent, 0.35)
        }

        // ---------------- Scrollable Device Sections ----------------
        Flickable {
            id: btFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: btCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: btCol
                width: btFlick.width
                spacing: 6

                Text {
                    visible: !Bluetooth.enabled
                    text: "Bluetooth is powered off."
                    font.family: Metrics.fontMain
                    font.pixelSize: 11
                    font.italic: true
                    color: Colors.muted
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 40
                }

                // Connected Devices Section
                Text {
                    visible: Bluetooth.enabled && Bluetooth.connectedList.length > 0
                    text: "CONNECTED (" + Bluetooth.connectedList.length + ")"
                    font.family: Metrics.fontMain
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    color: Colors.alpha(Colors.accent, 0.85)
                    Layout.topMargin: 2
                }

                Repeater {
                    model: Bluetooth.enabled ? Bluetooth.connectedList : []
                    DeviceRow {
                        required property var modelData
                        dev: modelData
                    }
                }

                // Paired Devices Section
                Text {
                    visible: Bluetooth.enabled && Bluetooth.pairedList.length > 0
                    text: "PAIRED DEVICES (" + Bluetooth.pairedList.length + ")"
                    font.family: Metrics.fontMain
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    color: Colors.alpha(Colors.accent, 0.85)
                    Layout.topMargin: 4
                }

                Repeater {
                    model: Bluetooth.enabled ? Bluetooth.pairedList : []
                    DeviceRow {
                        required property var modelData
                        dev: modelData
                    }
                }

                // Available Devices Section
                Text {
                    visible: Bluetooth.enabled && Bluetooth.availableList.length > 0
                    text: "AVAILABLE DEVICES (" + Bluetooth.availableList.length + ")"
                    font.family: Metrics.fontMain
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    color: Colors.alpha(Colors.accent, 0.85)
                    Layout.topMargin: 4
                }

                Repeater {
                    model: Bluetooth.enabled ? Bluetooth.availableList : []
                    DeviceRow {
                        required property var modelData
                        dev: modelData
                    }
                }

                Text {
                    visible: Bluetooth.enabled
                        && Bluetooth.connectedList.length === 0
                        && Bluetooth.pairedList.length === 0
                        && Bluetooth.availableList.length === 0
                    text: Bluetooth.discovering ? "Scanning for devices…" : "No Bluetooth devices found."
                    font.family: Metrics.fontMain
                    font.pixelSize: 11
                    font.italic: true
                    color: Colors.muted
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 40
                }
            }
        }
    }
}
