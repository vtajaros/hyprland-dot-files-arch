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
    cardWidth: 300
    cardHeight: 350
    cardRadius: 12
    cardPadding: 14
    morphEnabled: true
    fuseWithBar: true
    fillets: true
    filletLeft: false
    filletRight: true
    overshoot: 1.05
    originWidth: (anchorItem && anchorItem.width > 0) ? anchorItem.width : 180

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        // Header: Arch badge + User/Session Info + Spacer + Settings Gear
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            spacing: 10

            // Arch distro icon badge
            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                width: 34
                height: 34
                radius: 8
                color: Colors.alpha(Colors.accent, 0.14)
                border.width: 1
                border.color: Colors.alpha(Colors.accent, 0.28)

                Text {
                    anchors.centerIn: parent
                    text: "\uDB82\uDCC7" // Arch logo
                    font.family: Metrics.fontMain
                    font.pixelSize: 20
                    color: Colors.accent
                }
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    text: "Session"
                    font.family: Metrics.fontMain
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: Colors.fg
                }

                Text {
                    text: (Quickshell.env("USER") || "user") + " • Arch Linux"
                    font.family: Metrics.fontMain
                    font.pixelSize: 10
                    font.weight: Font.Normal
                    color: Colors.muted
                }
            }

            // Expanding spacer: pushes gear icon to the FAR RIGHT
            Item {
                Layout.fillWidth: true
            }

            // Settings Gear Button (Opens HKS Window) - Rightmost
            Rectangle {
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                width: 30
                height: 30
                radius: 7
                color: hksHover.containsMouse ? Colors.alpha(Colors.accent, 0.25) : Colors.alpha(Colors.surface, 0.8)
                border.width: 1
                border.color: hksHover.containsMouse ? Colors.accent : Colors.alpha(Colors.muted, 0.25)
                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on border.color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: "\uf013" // gear icon
                    font.family: Metrics.fontMain
                    font.pixelSize: 13
                    color: hksHover.containsMouse ? Colors.accent : Colors.fg
                }

                MouseArea {
                    id: hksHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.close();
                        Quickshell.execDetached([Quickshell.env("HOME") + "/Shared/Projects/hyprland-keybind-studio/scripts/hks-window", "--open"]);
                    }
                }
            }
        }

        // Subtle divider
        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Colors.alpha(Colors.muted, 0.15)
            Layout.topMargin: 2
            Layout.bottomMargin: 2
        }

        // Action rows
        Repeater {
            model: [
                {
                    icon: "\uDB80\uDF3E",
                    title: "Lock Screen",
                    subtitle: "Lock current session",
                    isDangerous: false,
                    accentColor: Colors.accent,
                    cmd: ["hyprlock"]
                },
                {
                    icon: "\uDB81\uDCB2",
                    title: "Suspend",
                    subtitle: "Sleep to RAM",
                    isDangerous: false,
                    accentColor: Colors.secondary,
                    cmd: ["systemctl", "suspend"]
                },
                {
                    icon: "\uDB80\uDF43",
                    title: "Log Out",
                    subtitle: "End Hyprland session",
                    isDangerous: false,
                    accentColor: Colors.warning,
                    cmd: ["hyprctl", "dispatch", "exit"]
                },
                {
                    icon: "\uDB81\uDC50",
                    title: "Restart",
                    subtitle: "Reboot computer",
                    isDangerous: false,
                    accentColor: Colors.accent,
                    cmd: ["systemctl", "reboot"]
                },
                {
                    icon: "\uDB81\uDC25",
                    title: "Shut Down",
                    subtitle: "Power off system",
                    isDangerous: true,
                    accentColor: Colors.critical,
                    cmd: ["systemctl", "poweroff"]
                }
            ]

            Rectangle {
                id: btnRect
                required property var modelData
                Layout.fillWidth: true
                height: 46
                radius: 8
                color: itemMouse.containsMouse
                    ? (modelData.isDangerous ? Colors.alpha(Colors.critical, 0.22) : Colors.alpha(modelData.accentColor, 0.16))
                    : Colors.alpha(Colors.surface, 0.75)
                border.width: 1
                border.color: itemMouse.containsMouse
                    ? (modelData.isDangerous ? Colors.alpha(Colors.critical, 0.65) : Colors.alpha(modelData.accentColor, 0.55))
                    : Colors.alpha(Colors.muted, 0.14)

                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on border.color { ColorAnimation { duration: 120 } }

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
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12

                    // Icon container
                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        width: 32
                        height: 32
                        radius: 7
                        color: itemMouse.containsMouse
                            ? (btnRect.modelData.isDangerous ? Colors.alpha(Colors.critical, 0.32) : Colors.alpha(btnRect.modelData.accentColor, 0.28))
                            : Colors.alpha(btnRect.modelData.isDangerous ? Colors.critical : btnRect.modelData.accentColor, 0.12)
                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            anchors.centerIn: parent
                            text: btnRect.modelData.icon
                            font.family: Metrics.fontMain
                            font.pixelSize: 16
                            color: btnRect.modelData.isDangerous && itemMouse.containsMouse
                                ? Colors.critical
                                : (itemMouse.containsMouse ? Colors.fg : btnRect.modelData.accentColor)
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }
                    }

                    // Title & subtitle column (Strictly left-aligned!)
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            horizontalAlignment: Text.AlignLeft
                            text: btnRect.modelData.title
                            font.family: Metrics.fontMain
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: itemMouse.containsMouse ? (btnRect.modelData.isDangerous ? Colors.critical : Colors.fg) : Colors.fg
                            Behavior on color { ColorAnimation { duration: 120 } }
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignLeft
                            horizontalAlignment: Text.AlignLeft
                            text: btnRect.modelData.subtitle
                            font.family: Metrics.fontMain
                            font.pixelSize: 10
                            color: Colors.muted
                        }
                    }
                }
            }
        }
    }
}
