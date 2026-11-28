import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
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

    PowerMenuCard {
        id: powerPopup
        barWindow: barWindow
        anchorItem: archSlot
    }

    TrayMenu {
        id: trayMenuPopup
        barWindow: barWindow
    }

    readonly property bool anyFusedPopupActive: {
        var list = [powerPopup, calendarPopup, mediaPopup, audioPopup, bluetoothPopup, networkPopup, trayMenuPopup];
        for (var i = 0; i < list.length; ++i) {
            var p = list[i];
            if (p && p.morphEnabled && p.fuseWithBar && (p.open || p.animProg > 0.001 || Boolean(p.switching)))
                return true;
        }
        return false;
    }

    Rectangle {
        id: barSurface
        anchors.fill: parent
        color: barWindow.anyFusedPopupActive ? Colors.bg : Colors.alpha(Colors.bg, 0.88)
        border.width: Metrics.borderSize
        border.color: Colors.border
        radius: Metrics.radius
        bottomLeftRadius: (powerPopup && (powerPopup.open || powerPopup.animProg > 0.001)) ? 0 : Metrics.radius

        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on border.color { ColorAnimation { duration: 300 } }

        ClippingRectangle {
            id: barVisualizerClip
            anchors.fill: parent
            anchors.margins: Metrics.borderSize
            radius: Math.max(0, Metrics.radius - Metrics.borderSize)
            bottomLeftRadius: (barSurface.bottomLeftRadius > 0) ? Math.max(0, Metrics.radius - Metrics.borderSize) : 0
            color: "transparent"
            readonly property bool visShow: Cava.barEnabled && (Cava.barWantsRun || Cava.hasSignal)
            visible: Cava.barEnabled && (Cava.hasSignal || visSingle.opacity > 0.01 || visSplitLeft.opacity > 0.01 || visSplitRight.opacity > 0.01)

            // Full / Left / Right zone renderer
            AudioVisualizer {
                id: visSingle
                visible: Cava.barZone !== "split"
                x: (Cava.barZone === "right") ? Math.max(0, clockPill.x + clockPill.width + 16) : 0
                y: 0
                width: {
                    if (Cava.barZone === "left") return Math.max(0, clockPill.x - 16);
                    if (Cava.barZone === "right") return Math.max(0, parent.width - x);
                    return parent.width;
                }
                height: parent.height
                style: Cava.barStyle
                align: Cava.barAlign
                channel: Cava.barChannel
                reverseFreq: Cava.barReverse
                invert: Cava.barInvert
                barCount: Cava.barBars
                fillOpacity: Cava.barOpacity
                maxHeightRatio: 0.84
                opacity: (Cava.barZone !== "split" && barVisualizerClip.visShow) ? 1.0 : 0.0
            }

            // Split zone renderers: independent Left & Right flanks around center clock
            AudioVisualizer {
                id: visSplitLeft
                visible: Cava.barZone === "split"
                x: 0
                y: 0
                width: Math.max(0, clockPill.x - 16)
                height: parent.height
                style: Cava.barLeftStyle
                align: Cava.barLeftAlign
                channel: Cava.barLeftChannel
                reverseFreq: Cava.barLeftReverse
                invert: Cava.barLeftInvert
                barCount: Cava.barLeftBars
                fillOpacity: Cava.barLeftOpacity
                maxHeightRatio: 0.84
                opacity: (Cava.barZone === "split" && Cava.barLeftEnabled && barVisualizerClip.visShow) ? 1.0 : 0.0
            }

            AudioVisualizer {
                id: visSplitRight
                visible: Cava.barZone === "split"
                x: Math.max(0, clockPill.x + clockPill.width + 16)
                y: 0
                width: Math.max(0, parent.width - x)
                height: parent.height
                style: Cava.barRightStyle
                align: Cava.barRightAlign
                channel: Cava.barRightChannel
                reverseFreq: Cava.barRightReverse
                invert: Cava.barRightInvert
                barCount: Cava.barRightBars
                fillOpacity: Cava.barRightOpacity
                maxHeightRatio: 0.84
                opacity: (Cava.barZone === "split" && Cava.barRightEnabled && barVisualizerClip.visShow) ? 1.0 : 0.0
            }
        }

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
                Layout.fillHeight: true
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
                    onClicked: Popups.toggle("power")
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
                text: Holidays.formatClock(clockPill.now)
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
                iconSource: Network.iconSource
                iconSize: 15
                alert: Network.isAlert
                dimmed: Network.dimmed
                tooltipText: Network.tooltip
                onTooltipTextChanged: {
                    if (hovered) barTooltip.show(networkSlot, tooltipText);
                }
                onHoverChanged: function(isHovered) {
                    if (isHovered) barTooltip.show(networkSlot, tooltipText);
                    else barTooltip.hide(networkSlot);
                }
                onClicked: Popups.toggle("network")
                onMiddleClicked: Network.checkConnectivity(true)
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

            // 5. SystemTray (monochrome overrides + soft palette-harmonized fallback)
            Item {
                id: trayContainer
                visible: Tray.count > 0
                implicitWidth: visible ? trayRow.implicitWidth : 0
                implicitHeight: Metrics.barHeight

                Row {
                    id: trayRow
                    anchors.centerIn: parent
                    spacing: 0

                    Repeater {
                        model: Tray.items

                        Item {
                            id: trayItemDelegate
                            required property var modelData
                            width: trayItemDelegate.isMono ? 24 : 26
                            height: Metrics.barHeight

                            readonly property bool isMono: Tray.isMonochrome(trayItemDelegate.modelData)
                            readonly property int iconSize: Tray.iconSize(trayItemDelegate.modelData)
                            readonly property color monoColor: {
                                if (trayMouseArea.containsMouse) return Colors.alpha(Colors.fg, 0.95);
                                if (Tray.isRecording(trayItemDelegate.modelData)) return Colors.critical;
                                if (Tray.isAttention(trayItemDelegate.modelData)) return Colors.warning;
                                return Colors.accent;
                            }

                            Image {
                                id: trayIconImage
                                width: trayItemDelegate.iconSize
                                height: trayItemDelegate.iconSize
                                anchors.centerIn: parent
                                fillMode: Image.PreserveAspectFit
                                sourceSize.width: Math.round(trayItemDelegate.iconSize * Screen.devicePixelRatio)
                                sourceSize.height: Math.round(trayItemDelegate.iconSize * Screen.devicePixelRatio)
                                source: Tray.iconSource(trayItemDelegate.modelData)
                                smooth: true
                                visible: false
                            }

                            ColorOverlay {
                                anchors.fill: trayIconImage
                                source: trayIconImage
                                visible: trayItemDelegate.isMono
                                color: trayItemDelegate.monoColor

                                Behavior on color {
                                    ColorAnimation { duration: 200; easing.type: Easing.OutCubic }
                                }
                            }

                            MultiEffect {
                                anchors.fill: trayIconImage
                                source: trayIconImage
                                visible: !trayItemDelegate.isMono
                                saturation: trayMouseArea.containsMouse ? -0.15 : -0.50
                                colorization: trayMouseArea.containsMouse ? 0.15 : 0.35
                                colorizationColor: Colors.accent

                                Behavior on saturation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                Behavior on colorization { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                Behavior on colorizationColor { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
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
