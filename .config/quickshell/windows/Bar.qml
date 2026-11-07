import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import "../theme"
import "../components"
import "../services"

PanelWindow {
    id: barWindow

    readonly property bool debug: Quickshell.env("QS_DEBUG") === "1"

    anchors {
        top: true
        left: true
        right: true
    }

    margins {
        top: Metrics.barMargins.top
        left: Metrics.barMargins.left
        right: Metrics.barMargins.right
    }

    implicitHeight: Metrics.barHeight
    // Compositor adds the 8px top margin -> total reserved strip = reservedStrip (46)
    exclusiveZone: Metrics.barHeight
    color: "transparent"

    WlrLayershell.namespace: "qs-bar"
    WlrLayershell.layer: WlrLayer.Top

    BarTooltip {
        id: barTooltip
        barWindow: barWindow
    }

    CalendarCard {
        id: calendarPopup
        barWindow: barWindow
        anchorItem: clockPill
    }

    MediaCard {
        id: mediaPopup
        barWindow: barWindow
        anchorItem: mprisPill
    }

    AudioCard {
        id: audioPopup
        barWindow: barWindow
        anchorItem: audioSlot
    }

    BluetoothCard {
        id: bluetoothPopup
        barWindow: barWindow
        anchorItem: bluetoothSlot
    }

    NetworkCard {
        id: networkPopup
        barWindow: barWindow
        anchorItem: networkSlot
    }

    HksCard {
        id: hksPopup
        barWindow: barWindow
        anchorItem: archSlot
    }

    TrayMenu {
        id: trayMenuPopup
        barWindow: barWindow
    }

    Rectangle {
        id: barSurface
        anchors.fill: parent
        color: Colors.alpha(Colors.bg, 0.88)
        border.width: Metrics.borderSize
        border.color: Colors.alpha(Colors.accent, 0.35)
        radius: Metrics.radius

        Behavior on color { ColorAnimation { duration: 300 } }
        Behavior on border.color { ColorAnimation { duration: 300 } }

        MouseArea {
            anchors.fill: parent
            onClicked: Popups.closeAll()
        }

        // ---------------- Left: distro + workspaces ----------------
        RowLayout {
            id: leftRow
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Metrics.borderSize + 2
            spacing: 6

            Item {
                id: archSlot
                // padding: 0 4 0 10
                implicitWidth: distro.implicitWidth + 10 + 4
                implicitHeight: distro.implicitHeight
                Text {
                    id: distro
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\uDB82\uDCC7"   // nf-md-arch (U+F08C7)
                    font.family: Metrics.fontMain
                    font.pixelSize: 28
                    color: Colors.accent
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Popups.toggle("hks")
                }
            }

            Row {
                spacing: 0
                Repeater {
                    model: Hyprland.workspaceCount
                    WorkspaceButton {
                        required property int index
                        wsId: index + 1
                        debug: barWindow.debug
                    }
                }
            }
        }

        // ---------------- Center: clock ----------------
        Pill {
            id: clockPill
            anchors.centerIn: parent
            debug: barWindow.debug

            property date now: new Date()

            Text {
                text: Qt.formatDateTime(clockPill.now, "ddd, MMM dd HH:mm")
                font.family: Metrics.fontMain
                font.pixelSize: Metrics.fontSize
                font.weight: Metrics.fontWeight
                color: Colors.accent
            }

            Timer {
                interval: 1000
                running: true
                repeat: true
                onTriggered: clockPill.now = new Date()
            }

            onClicked: Popups.toggle("calendar")
        }

        // ---------------- Right: MPRIS pill + hardware group ----------------
        Pill {
            id: mprisPill
            visible: Media.hasPlayer
            anchors.right: hardwareGroup.left
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            debug: barWindow.debug

            Marquee {
                prefixIcon: Media.barIcon
                rawText: Media.barText
                playing: Media.isPlaying
            }

            onClicked: Popups.toggle("media")
            onMiddleClicked: Media.togglePlaying()
            onRightClicked: Media.next()
            onScrolled: function(delta) {
                Media.stepVolume(delta);
            }
        }

        Row {
            id: hardwareGroup
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin: Metrics.borderSize + 8
            spacing: 0

            // 1. Network (Wi-Fi / Ethernet / Disconnected)
            BarIconSlot {
                id: networkSlot
                text: Network.icon
                dimmed: Network.dimmed
                tooltipText: Network.tooltip
                onHoverChanged: function(isHovered) {
                    if (isHovered) barTooltip.show(networkSlot, tooltipText);
                    else barTooltip.hide(networkSlot);
                }
                onClicked: Popups.toggle("network")
                onRightClicked: Quickshell.execDetached(["nm-connection-editor"])
            }

            // 2. Bluetooth
            BarIconSlot {
                id: bluetoothSlot
                text: Bluetooth.icon
                dimmed: Bluetooth.dimmed
                tooltipText: Bluetooth.tooltip
                onHoverChanged: function(isHovered) {
                    if (isHovered) barTooltip.show(bluetoothSlot, tooltipText);
                    else barTooltip.hide(bluetoothSlot);
                }
                onClicked: Popups.toggle("bluetooth")
                onRightClicked: Quickshell.execDetached(["blueman-manager"])
            }

            // 3. PipeWire / PulseAudio
            BarIconSlot {
                id: audioSlot
                text: Audio.icon
                dimmed: Audio.muted
                tooltipText: Audio.tooltip
                onHoverChanged: function(isHovered) {
                    if (isHovered) barTooltip.show(audioSlot, tooltipText);
                    else barTooltip.hide(audioSlot);
                }
                onClicked: Popups.toggle("audio")
                onRightClicked: Quickshell.execDetached(["pavucontrol"])
                onMiddleClicked: Audio.toggleMute()
                onScrolled: function(delta) {
                    Audio.stepVolume(delta);
                }
            }

            // 4. Battery (BAT1 with Omarchy dual-signal UPower logic + Waybar warning/critical/full rules)
            BarIconSlot {
                id: batterySlot
                visible: Power.visibleInBar
                text: Power.label
                warning: Power.isWarning
                critical: Power.isCritical
                tooltipText: Power.tooltip
                onHoverChanged: function(isHovered) {
                    if (isHovered) barTooltip.show(batterySlot, tooltipText);
                    else barTooltip.hide(batterySlot);
                }
            }

            // 5. SystemTray (15px icons, 6px spacing, Omarchy physical-DPI rendering)
            Item {
                id: trayContainer
                visible: Tray.count > 0
                implicitWidth: visible ? (trayRow.implicitWidth + 12) : 0
                implicitHeight: Metrics.barHeight

                Row {
                    id: trayRow
                    anchors.centerIn: parent
                    spacing: 6

                    Repeater {
                        model: Tray.items

                        Item {
                            id: trayItemDelegate
                            required property var modelData
                            width: 15
                            height: 15

                            readonly property bool tintable: Tray.isTintable(trayItemDelegate.modelData)

                            Image {
                                id: trayIconImage
                                anchors.fill: parent
                                fillMode: Image.PreserveAspectFit
                                sourceSize.width: Math.round(15 * Screen.devicePixelRatio)
                                sourceSize.height: Math.round(15 * Screen.devicePixelRatio)
                                source: Tray.iconSource(trayItemDelegate.modelData)
                                smooth: true
                                visible: !trayItemDelegate.tintable
                            }

                            MultiEffect {
                                anchors.fill: trayIconImage
                                source: trayIconImage
                                visible: trayItemDelegate.tintable
                                colorization: 1.0
                                colorizationColor: trayMouseArea.containsMouse ? Colors.alpha(Colors.fg, 0.95) : Colors.accent
                            }

                            MouseArea {
                                id: trayMouseArea
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                cursorShape: Qt.PointingHandCursor
                                onEntered: {
                                    if (Popups.activePopout === null && !trayMenuPopup.open) {
                                        barTooltip.show(trayItemDelegate, Tray.tooltipFor(trayItemDelegate.modelData));
                                    }
                                }
                                onExited: barTooltip.hide(trayItemDelegate)
                                onClicked: function(mouse) {
                                    barTooltip.hideImmediately();
                                    if (mouse.button === Qt.RightButton) {
                                        if (trayItemDelegate.modelData.hasMenu || trayItemDelegate.modelData.menu) {
                                            trayMenuPopup.openMenu(trayItemDelegate, trayItemDelegate.modelData);
                                        } else {
                                            var pt = trayItemDelegate.mapToItem(barWindow.contentItem, mouse.x, mouse.y);
                                            trayItemDelegate.modelData.display(barWindow, Math.round(pt.x), Math.round(pt.y));
                                        }
                                    } else if (mouse.button === Qt.MiddleButton) {
                                        trayItemDelegate.modelData.secondaryActivate();
                                    } else if (trayItemDelegate.modelData.onlyMenu) {
                                        if (trayItemDelegate.modelData.hasMenu || trayItemDelegate.modelData.menu) {
                                            trayMenuPopup.openMenu(trayItemDelegate, trayItemDelegate.modelData);
                                        } else {
                                            var pt = trayItemDelegate.mapToItem(barWindow.contentItem, mouse.x, mouse.y);
                                            trayItemDelegate.modelData.display(barWindow, Math.round(pt.x), Math.round(pt.y));
                                        }
                                    } else {
                                        trayItemDelegate.modelData.activate();
                                    }
                                }
                                onWheel: function(wheel) {
                                    trayItemDelegate.modelData.scroll(wheel.angleDelta.y, false);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
