import QtQuick
import QtQuick.Layouts
import Quickshell
import "../theme"
import "../components"
import "../services"

PopupPanel {
    id: root

    panelName: "power"
    leftAligned: true
    leftMargin: 14
    topOffset: Metrics.reservedStrip + 8
    cardWidth: 240
    cardHeight: 270
    cardRadius: 10
    cardPadding: 12
    morphEnabled: true
    fuseWithBar: true
    overshoot: 1.06
    originWidth: (anchorItem && anchorItem.width > 0) ? anchorItem.width : 180

    ColumnLayout {
        anchors.fill: parent
        spacing: 5

        // Header: Arch logo + Session + Gear (HKS)
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            spacing: 8

            Text {
                text: "\uDB82\uDCC7" // Arch logo
                font.family: Metrics.fontMain
                font.pixelSize: 18
                color: Colors.accent
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    text: "Session"
                    font.family: Metrics.fontMain
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: Colors.fg
                }

                Text {
                    text: (Quickshell.env("USER") || "user") + " • power menu"
                    font.family: Metrics.fontMain
                    font.pixelSize: 9
                    color: Colors.muted
                }
            }

            // Settings Gear Button (Opens HKS Window)
            Rectangle {
                width: 24
                height: 24
                radius: 5
                color: hksHover.containsMouse ? Colors.alpha(Colors.accent, 0.25) : Colors.alpha(Colors.surface, 0.8)
                border.width: 1
                border.color: hksHover.containsMouse ? Colors.accent : Colors.alpha(Colors.muted, 0.25)
                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on border.color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: "\uf013" // gear icon
                    font.family: Metrics.fontMain
                    font.pixelSize: 12
                    color: hksHover.containsMouse ? Colors.accent : Colors.fg
                }

                MouseArea {
                    id: hksHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.close();
                        Quickshell.execDetached([Quickshell.env("HOME") + "/Shared/Projects/hyprland-keybind-studio/scripts/hks-window"]);
                    }
                }
            }
        }

        // Divider
        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Colors.alpha(Colors.muted, 0.18)
            Layout.topMargin: 2
            Layout.bottomMargin: 2
        }

        // Action rows
        Repeater {
            model: [
                {
                    icon: "\uDB80\uDF3E",
                    title: "Lock Screen",
                    isDangerous: false,
                    accentColor: Colors.accent,
                    cmd: ["hyprlock"]
                },
                {
                    icon: "\uDB81\uDCB2",
                    title: "Suspend",
                    isDangerous: false,
                    accentColor: Colors.secondary,
                    cmd: ["systemctl", "suspend"]
                },
                {
                    icon: "\uDB80\uDF43",
                    title: "Log Out",
                    isDangerous: false,
                    accentColor: Colors.warning,
                    cmd: ["hyprctl", "dispatch", "exit"]
                },
                {
                    icon: "\uDB81\uDC50",
                    title: "Restart",
                    isDangerous: false,
                    accentColor: Colors.accent,
                    cmd: ["systemctl", "reboot"]
                },
                {
                    icon: "\uDB81\uDC25",
                    title: "Shut Down",
                    isDangerous: true,
                    accentColor: Colors.critical,
                    cmd: ["systemctl", "poweroff"]
                }
            ]

            Rectangle {
                id: btnRect
                required property var modelData
                Layout.fillWidth: true
                height: 38
                radius: 6
                color: itemMouse.containsMouse
                    ? (modelData.isDangerous ? Colors.alpha(Colors.critical, 0.20) : Colors.elevated)
                    : Colors.surface
                border.width: itemMouse.containsMouse ? 1 : 0
                border.color: modelData.isDangerous ? Colors.alpha(Colors.critical, 0.6) : Colors.alpha(Colors.accent, 0.5)

                Behavior on color { ColorAnimation { duration: 100 } }
                Behavior on border.color { ColorAnimation { duration: 100 } }

                MouseArea {
                    id: itemMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.close();
                        Quickshell.execDetached(btnRect.modelData.cmd);
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    // Icon container
                    Rectangle {
                        width: 26
                        height: 26
                        radius: 5
                        color: itemMouse.containsMouse
                            ? (btnRect.modelData.isDangerous ? Colors.alpha(Colors.critical, 0.30) : Colors.alpha(btnRect.modelData.accentColor, 0.25))
                            : Colors.alpha(btnRect.modelData.isDangerous ? Colors.critical : btnRect.modelData.accentColor, 0.12)
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            anchors.centerIn: parent
                            text: btnRect.modelData.icon
                            font.family: Metrics.fontMain
                            font.pixelSize: 14
                            color: btnRect.modelData.isDangerous && itemMouse.containsMouse
                                ? Colors.critical
                                : (itemMouse.containsMouse ? Colors.fg : btnRect.modelData.accentColor)
                            Behavior on color { ColorAnimation { duration: 100 } }
                        }
                    }

                    // Title
                    Text {
                        Layout.fillWidth: true
                        text: btnRect.modelData.title
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: itemMouse.containsMouse ? (btnRect.modelData.isDangerous ? Colors.critical : Colors.accent) : Colors.fg
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }
                }
            }
        }
    }
}
