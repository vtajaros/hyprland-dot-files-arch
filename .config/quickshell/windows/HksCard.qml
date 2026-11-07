import QtQuick
import Quickshell
import "../theme"
import "../components"
import "file:/home/delata/Shared/Projects/hyprland-keybind-studio/frontend/pages" as HksPages

PopupPanel {
    id: root

    panelName: "hks"
    leftAligned: true
    leftMargin: 14
    topOffset: Metrics.reservedStrip + 8
    cardWidth: 760
    cardHeight: 560
    cardRadius: 10
    cardPadding: 0
    morphEnabled: true
    fuseWithBar: true
    overshoot: 1.06
    originWidth: (anchorItem && anchorItem.width > 0) ? anchorItem.width : 180

    Column {
        anchors.fill: parent

        // Header bar
        Rectangle {
            width: parent.width
            height: 44
            radius: 10
            color: Colors.surface

            // Square off bottom corners so only top corners of the header are rounded
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 10
                color: Colors.surface
            }

            // Bottom border
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: Colors.alpha(Colors.muted, 0.2)
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\uf11c" // keyboard icon
                    font.family: Metrics.fontMain
                    font.pixelSize: 15
                    color: Colors.accent
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Hyprland Keybind Studio"
                    font.family: Metrics.fontMain
                    font.pixelSize: Metrics.fontSize
                    font.weight: Font.Bold
                    color: Colors.fg
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: modeBadge.implicitWidth + 8
                    height: 16
                    radius: 4
                    color: Colors.alpha(Colors.accent, 0.15)

                    Text {
                        id: modeBadge
                        anchors.centerIn: parent
                        text: "popup"
                        font.family: Metrics.fontMain
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                        color: Colors.accent
                    }
                }
            }
        }

        // Shared List Content
        HksPages.AllKeybindings {
            width: parent.width
            height: parent.height - 44
            onRequestClose: root.close()
        }
    }
}
